## 04_pull_transaction_aggregates.R ----
##
## Pull Dewey aggregation data. Needs to be done in shards (API limitation)
##
## Inputs:
##    - code/secrets.R
##    - data_private/coding/candidate_gtins.csv
## Outputs:
##    - data_private/dewey_raw/transaction_shards/*.snappy.parquet
##    - data_private/manifests/transactions_manifest.csv
##    - data_private/dewey_digest_transactions.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)
library(DBI)
source(here::here("code", "utils.R"))
source(here::here("code", "secrets.R"))

## Constants ----
## In some environments, {config} doesn't seem to pick up the yml. Just set
## the filepath manually.
CONFIG_PATH <- here::here("config.yml")
MEMORY_LIMIT <- config::get("memory_limit", file = CONFIG_PATH)
HTTP_RETRIES <- config::get("http_retries", file = CONFIG_PATH)
HTTP_TIMEOUT <- config::get("http_timeout", file = CONFIG_PATH)
GROUPING_SET_VERSION <- "base-storemonth-plus-gtinmonth-v1"
TABLE_NAME <- "transactions"
SHARD_DIR <- here::here("data_private", "dewey_raw", "transaction_shards")
CANDIDATES_PATH <- here::here("data_private", "coding", "candidate_gtins.csv")
MANIFEST_PATH <- here::here(
    "data_private",
    "manifests",
    "transactions_manifest.csv"
)
DIGEST_PATH <- here::here("data_private", "dewey_digest_transactions.csv")

## Infrastructure ----
fs::dir_create(SHARD_DIR)
fs::dir_create(fs::path_dir(MANIFEST_PATH))
fs::dir_create(fs::path_dir(DIGEST_PATH))

## Helper functions ----
recode_signed_url <- function(x) {
    stringr::str_replace_all(x, "https://[^'\"[:space:]]+", "<url redacted>")
}

return_target_gtins <- function(path) {
    send_df <- readr::read_csv(
        path,
        col_types = readr::cols(gtin = readr::col_character())
    ) |>
        dplyr::transmute(gtin = stringr::str_pad(gtin, 14, pad = "0"))

    dplyr::bind_rows(
        send_df,
        send_df |>
            dplyr::filter(stringr::str_sub(gtin, 1, 2) == "00") |>
            dplyr::mutate(gtin = stringr::str_sub(gtin, 3, 14))
    ) |>
        dplyr::distinct(gtin)
}

return_shard_sql <- function(url, dest, fingerprint_list) {
    kv_pairs <- fingerprint_list |>
        purrr::imap_chr(function(value, key) {
            sprintf("%s: '%s'", key, value)
        }) |>
        paste(collapse = ", ")

    sprintf(
        "
COPY (
  SELECT GROUPING_ID(store_key, month_key, category_key, subcategory_key,
                     scan_key, target_gtin, target_date, gtin_all)
             AS grouping_id,
         store_key, month_key, category_key, subcategory_key, scan_key,
         target_gtin, target_date, gtin_all,
         sum(QUANTITY) AS quantity,
         sum(TOTAL_REVENUE_AMOUNT) AS revenue,
         sum(TRANSACTION_COUNT) AS transaction_count,
         sum(QUANTITY_WITH_DISCOUNT) AS quantity_with_discount,
         sum(TRANSACTION_COUNT_WITH_DISCOUNT)
             AS transaction_count_with_discount,
         min(QUANTITY) AS min_quantity,
         count(*) AS n_rows
  FROM (
    SELECT CAST(STORE_ID AS BIGINT) AS store_key,
           date_trunc('month', DATE) AS month_key,
           coalesce(CATEGORY, NONSCAN_CATEGORY) AS category_key,
           SUBCATEGORY AS subcategory_key,
           CASE WHEN SCAN_TYPE = 'GTIN' AND GTIN IN ('0', 'UPCE_ERROR')
                THEN 'GTIN_SENTINEL' ELSE SCAN_TYPE END AS scan_key,
           CASE WHEN SCAN_TYPE = 'GTIN' AND GTIN IN (SELECT gtin FROM targets)
                THEN GTIN END AS target_gtin,
           CASE WHEN SCAN_TYPE = 'GTIN' AND GTIN IN (SELECT gtin FROM targets)
                THEN DATE END AS target_date,
           CASE WHEN SCAN_TYPE = 'GTIN' AND GTIN NOT IN ('0', 'UPCE_ERROR')
                THEN GTIN END AS gtin_all,
           QUANTITY, TOTAL_REVENUE_AMOUNT, TRANSACTION_COUNT,
           QUANTITY_WITH_DISCOUNT, TRANSACTION_COUNT_WITH_DISCOUNT
    FROM read_parquet('%s')
  )
  GROUP BY GROUPING SETS (
    (store_key, month_key, category_key, subcategory_key, scan_key,
     target_gtin, target_date),
    (gtin_all, month_key)
  )
) TO '%s' (FORMAT PARQUET, COMPRESSION SNAPPY, KV_METADATA {%s})",
        url,
        dest,
        kv_pairs
    )
}

return_shard_fingerprint <- function(con, path) {
    out <- tryCatch(
        DBI::dbGetQuery(
            con,
            sprintf(
                "SELECT key::VARCHAR AS key, value::VARCHAR AS value
             FROM parquet_kv_metadata('%s')",
                path
            )
        ),
        error = function(e) {
            NULL
        }
    )

    if (is.null(out) || nrow(out) == 0) {
        return(NULL)
    }

    purrr::set_names(out$value, out$key)
}

flag_shard_current <- function(con, path, fingerprint_list) {
    if (!fs::file_exists(path)) {
        return(FALSE)
    }

    stored <- return_shard_fingerprint(con, path)

    if (is.null(stored)) {
        return(FALSE)
    }

    wanted <- unlist(fingerprint_list)

    all(names(wanted) %in% names(stored)) &&
        all(stored[names(wanted)] == wanted)
}

pull_one_shard <- function(url, dest, fingerprint_list, target_df) {
    con <- DBI::dbConnect(duckdb::duckdb())
    on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

    DBI::dbExecute(con, sprintf("SET memory_limit = '%s'", MEMORY_LIMIT))
    DBI::dbExecute(con, sprintf("SET temp_directory = '%s'", tempdir()))
    DBI::dbExecute(con, "INSTALL httpfs")
    DBI::dbExecute(con, "LOAD httpfs")
    DBI::dbExecute(con, "SET http_keep_alive = true")
    DBI::dbExecute(con, sprintf("SET http_retries = %d", HTTP_RETRIES))
    DBI::dbExecute(con, sprintf("SET http_timeout = %d", HTTP_TIMEOUT))
    duckdb::duckdb_register(con, "targets", target_df)

    scratch <- fs::file_temp(tmp_dir = fs::path_dir(dest), ext = "tmp")

    tryCatch(
        DBI::dbExecute(con, return_shard_sql(url, scratch, fingerprint_list)),
        error = function(e) {
            stop(recode_signed_url(conditionMessage(e)), call. = FALSE)
        }
    )

    fs::file_move(scratch, dest)
}

## Data ----
target_df <- return_target_gtins(CANDIDATES_PATH)

manifest_df <- get_dewey_manifest(
    DEWEY_TRANSACTIONS,
    DEWEY_API_KEY,
    TABLE_NAME
)

## Processing ----
fs::dir_ls(SHARD_DIR, glob = "*.tmp") |>
    fs::file_delete()

audit_con <- DBI::dbConnect(duckdb::duckdb())
purrr::walk(
    c(
        sprintf("SET memory_limit = '%s'", MEMORY_LIMIT),
        sprintf("SET temp_directory = '%s'", tempdir())
    ),
    function(x) {
        DBI::dbExecute(audit_con, x)
    }
)
duckdb::duckdb_register(audit_con, "targets", target_df)

fingerprint_list <- list(
    send_hash = DBI::dbGetQuery(
        audit_con,
        "SELECT md5(string_agg(gtin, ',' ORDER BY gtin)) AS h FROM targets"
    )$h,
    grouping_set_version = GROUPING_SET_VERSION
)

manifest_df |>
    dplyr::select(link, file_name, file_size_bytes) |>
    purrr::pwalk(function(link, file_name, file_size_bytes) {
        dest <- fs::path(SHARD_DIR, file_name)
        shard_fingerprint <- c(
            fingerprint_list,
            list(source_bytes = sprintf("%.0f", file_size_bytes))
        )

        if (!flag_shard_current(audit_con, dest, shard_fingerprint)) {
            pull_one_shard(link, dest, shard_fingerprint, target_df)
        }
    })

DBI::dbDisconnect(audit_con, shutdown = TRUE)

digest_df <- manifest_df |>
    dplyr::summarize(
        n_files = dplyr::n(),
        total_bytes = sum(file_size_bytes),
        min_partition_key = min(partition_key),
        max_partition_key = max(partition_key),
        retrieved_on = Sys.Date(),
        .by = table_name
    )

table_manifest_df <- dplyr::select(manifest_df, -link)

## Save ----
readr::write_csv(table_manifest_df, MANIFEST_PATH)
readr::write_csv(digest_df, DIGEST_PATH)
