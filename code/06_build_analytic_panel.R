## 06_build_analytic_panel.R ----
##
## Create the analytic files across different levels of aggregation.
##
## Inputs:
##    - data_private/dewey_raw/transaction_shards/*.snappy.parquet
##    - data_private/dewey_raw/reference/master_gtin/*.snappy.parquet
##    - data_private/coding/sku_classification.csv
## Outputs:
##    - data_private/derived/panel_store_month.parquet
##    - data_private/derived/panel_store_month_subcategory.parquet
##    - data_private/derived/panel_gtin_month_panelwide.parquet

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)
library(dbplyr)
library(DBI)

## Constants ----
CONFIG_PATH <- here::here("config.yml")
MEMORY_LIMIT <- config::get("memory_limit", file = CONFIG_PATH)
BASE_FILTER_SQL <- "grouping_id = 1"
GTIN_MONTH_FILTER_SQL <- "grouping_id = 190 AND gtin_all IS NOT NULL"
MEASURES <- c("quantity", "n_rows")
GTIN_MONTH_MEASURES <- "quantity"
FLAGS_7OH <- c("is_7oh_or_pseudoindoxyl", "is_7oh")
SHARD_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "transaction_shards",
    "*.parquet"
)
MASTER_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "reference",
    "master_gtin",
    "*.parquet"
)
CLASSIFICATION_PATH <- here::here(
    "data_private",
    "coding",
    "sku_classification.csv"
)
DERIVED_DIR <- here::here("data_private", "derived")
STORE_MONTH_PATH <- here::here(DERIVED_DIR, "panel_store_month.parquet")
STORE_MONTH_SUBCATEGORY_PATH <- here::here(
    DERIVED_DIR,
    "panel_store_month_subcategory.parquet"
)
GTIN_MONTH_PATH <- here::here(
    DERIVED_DIR,
    "panel_gtin_month_panelwide.parquet"
)
DUCKDB_PRAGMAS <- c(
    sprintf("SET memory_limit = '%s'", MEMORY_LIMIT),
    sprintf("SET temp_directory = '%s'", tempdir()),
    "SET preserve_insertion_order = false"
)

## Helper functions ----
return_sku_mapping <- function(path) {
    classification_df <- readr::read_csv(
        path,
        show_col_types = FALSE,
        col_types = readr::cols(gtin = readr::col_character())
    ) |>
        dplyr::transmute(
            canonical_gtin = stringr::str_pad(gtin, 14, pad = "0"),
            sku_group = dplyr::if_else(
                is_validated,
                "kratom",
                "kratom_unvalidated"
            ),
            dplyr::across(dplyr::all_of(FLAGS_7OH), function(x) {
                dplyr::coalesce(x, FALSE)
            })
        )

    padded_df <- dplyr::mutate(classification_df, gtin = canonical_gtin)

    sliced_df <- classification_df |>
        dplyr::filter(stringr::str_sub(canonical_gtin, 1, 2) == "00") |>
        dplyr::mutate(gtin = stringr::str_sub(canonical_gtin, 3, 14))

    expanded_df <- dplyr::bind_rows(padded_df, sliced_df)

    expanded_df |>
        dplyr::distinct(gtin, .keep_all = TRUE) |>
        dplyr::select(gtin, sku_group, dplyr::all_of(FLAGS_7OH))
}

return_parquet_tbl <- function(con, glob, filter_sql = NULL) {
    query <- sprintf("SELECT * FROM read_parquet('%s')", glob)

    if (!is.null(filter_sql)) {
        query <- sprintf("%s WHERE %s", query, filter_sql)
    }

    dplyr::tbl(con, dbplyr::sql(query))
}

return_shard_panel <- function(con, group_cols, filter_sql) {
    return_parquet_tbl(con, SHARD_GLOB, filter_sql) |>
        dplyr::left_join(
            dplyr::tbl(con, "sku"),
            by = c("target_gtin" = "gtin")
        ) |>
        dplyr::mutate(
            sku_group = dplyr::if_else(
                is.na(target_gtin),
                "nontarget",
                dplyr::coalesce(sku_group, "unmatched")
            ),
            dplyr::across(dplyr::all_of(FLAGS_7OH), function(x) {
                dplyr::coalesce(x, FALSE)
            })
        ) |>
        dplyr::group_by(dplyr::across(dplyr::all_of(group_cols))) |>
        dplyr::summarize(
            dplyr::across(
                dplyr::all_of(MEASURES),
                function(x) {
                    sum(x, na.rm = TRUE)
                }
            ),
            .groups = "drop"
        )
}

create_panel_file <- function(con, panel_tbl, dest) {
    copy_sql <- sprintf(
        "COPY (%s) TO '%s' (FORMAT PARQUET, COMPRESSION SNAPPY)",
        dbplyr::sql_render(panel_tbl),
        dest
    )

    invisible(DBI::dbExecute(con, copy_sql))
}

## Infrastructure ----
fs::dir_create(DERIVED_DIR)
con <- DBI::dbConnect(duckdb::duckdb())
purrr::walk(DUCKDB_PRAGMAS, function(x) {
    DBI::dbExecute(con, x)
})

## Data ----
sku_df <- return_sku_mapping(CLASSIFICATION_PATH)
duckdb::duckdb_register(con, "sku", sku_df)

master_tbl <- return_parquet_tbl(con, MASTER_GLOB)
master_keys_tbl <- dplyr::union(
    dplyr::transmute(master_tbl, gtin_key = GTIN),
    master_tbl |>
        dplyr::filter(substr(GTIN, 1, 2) == "00") |>
        dplyr::transmute(gtin_key = substr(GTIN, 3, 14))
)

## Panels ----
create_panel_file(
    con,
    return_shard_panel(
        con,
        c("store_key", "month_key", "scan_key", "sku_group", FLAGS_7OH),
        BASE_FILTER_SQL
    ),
    STORE_MONTH_PATH
)

create_panel_file(
    con,
    return_shard_panel(
        con,
        c(
            "store_key",
            "month_key",
            "category_key",
            "subcategory_key",
            "scan_key",
            "sku_group",
            FLAGS_7OH
        ),
        BASE_FILTER_SQL
    ),
    STORE_MONTH_SUBCATEGORY_PATH
)

gtin_month_tbl <- return_parquet_tbl(con, SHARD_GLOB, GTIN_MONTH_FILTER_SQL) |>
    dplyr::left_join(
        dplyr::mutate(master_keys_tbl, in_master = TRUE),
        by = c("gtin_all" = "gtin_key")
    ) |>
    dplyr::mutate(in_master = dplyr::coalesce(in_master, FALSE)) |>
    dplyr::group_by(gtin_all, month_key, in_master) |>
    dplyr::summarize(
        dplyr::across(
            dplyr::all_of(GTIN_MONTH_MEASURES),
            function(x) {
                sum(x, na.rm = TRUE)
            }
        ),
        .groups = "drop"
    )

create_panel_file(con, gtin_month_tbl, GTIN_MONTH_PATH)

## Clean up ----
DBI::dbDisconnect(con, shutdown = TRUE)
