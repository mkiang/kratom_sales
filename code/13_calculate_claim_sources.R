## 13_calculate_claim_sources.R ----
##
## Build the claim-source table from the verification record and grades.
##
## Inputs:
##    - code/secrets.R
##    - data_private/coding/verified_gtins.csv
##    - data_private/coding/verified_gtin_sources.csv
##    - verification/records/verified_gtins_pre_review.csv
##    - verification/records/claims_pre_review.csv
##    - verification/records/claim_rows_pre_review.csv
##    - verification/records/record_hashes.csv
##    - verification/records/record_inputs.csv
##    - verification/grades/exports/*.csv
##    - data_private/coding/sku_classification.csv
##    - data_private/dewey_raw/transaction_shards/*.snappy.parquet
##    - data_private/dewey_raw/reference/stores_info/*.snappy.parquet
## Outputs:
##    - data/claim_sources.csv
##    - data_private/coding/claim_sources_unredacted.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(digest)
library(duckdb)
library(dbplyr)
library(DBI)
source(here::here("code", "secrets.R"))

## Constants ----
CONFIG_PATH <- here::here("config.yml")
MEMORY_LIMIT <- config::get("memory_limit", file = CONFIG_PATH)
START_DATE <- as.Date(config::get("start_date", file = CONFIG_PATH))
END_DATE <- as.Date(config::get("end_date", file = CONFIG_PATH))
EXCLUDED_JURISDICTIONS <- unlist(
    config::get("excluded_jurisdictions", file = CONFIG_PATH)
)
FLAG_7OH <- sprintf("is_%s", config::get("definition_7oh", file = CONFIG_PATH))
VERIFICATION_PATH <- here::here(
    config::get("verification", file = CONFIG_PATH)$file
)
SUPPRESSION <- config::get("claim_sources", file = CONFIG_PATH)
RECORDS_DIR <- here::here("verification", "records")
PRE_REVIEW_PATH <- here::here(RECORDS_DIR, "verified_gtins_pre_review.csv")
CLAIMS_PATH <- here::here(RECORDS_DIR, "claims_pre_review.csv")
CLAIM_ROWS_PATH <- here::here(RECORDS_DIR, "claim_rows_pre_review.csv")
HASHES_PATH <- here::here(RECORDS_DIR, "record_hashes.csv")
INPUTS_PATH <- here::here(RECORDS_DIR, "record_inputs.csv")
EXPORTS_DIR <- here::here("verification", "grades", "exports")
SOURCES_PATH <- here::here(
    "data_private",
    "coding",
    "verified_gtin_sources.csv"
)
CLASSIFICATION_PATH <- here::here(
    "data_private",
    "coding",
    "sku_classification.csv"
)
SHARD_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "transaction_shards",
    "*.parquet"
)
STORES_INFO_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "reference",
    "stores_info",
    "*.parquet"
)
OUT_PATH <- here::here("data", "claim_sources.csv")
PRIVATE_OUT_PATH <- here::here(
    "data_private",
    "coding",
    "claim_sources_unredacted.csv"
)
DUCKDB_PRAGMAS <- c(
    sprintf("SET memory_limit = '%s'", MEMORY_LIMIT),
    sprintf("SET temp_directory = '%s'", tempdir()),
    "SET preserve_insertion_order = false"
)

GRADERS <- c("A", "B")
TABLE_STATUSES <- c("verified", "not_kratom")
SETTLED_RULE <- "settled_by_code"
CHANGED_RULE <- "changed_on_review"
CLAIM_NAMES <- c(
    barcode = "identifies_product",
    kratom = "kratom_related",
    oh7 = "contains_7oh",
    pi = "contains_pseudoindoxyl",
    form = "form"
)
CONFIRMING_CHOICES <- c(
    one_page = "supports",
    two_sites = "supports",
    every_row = "does_not_count"
)
REJECTING_CHOICES <- c("does_not_support", "counts")
PRIVATE_TEXT <- "[removed for privacy]"
PRIVATE_PATTERN <- paste(
    PRIVATE_TERMS[PRIVATE_TERMS != ""],
    collapse = "|"
)

FLAGS_7OH <- c(
    "is_7oh_or_pseudoindoxyl",
    "is_7oh",
    "is_7oh_or_pseudoindoxyl_any_evidence",
    "is_concentrated_7oh_label",
    "is_7oh_or_pseudoindoxyl_label",
    "is_concentrated_7oh_brand"
)
PARTITIONS <- c(
    list("all"),
    as.list(FLAGS_7OH),
    list(c("product_form", FLAG_7OH), c("product_form", "flavor_status"))
)

## Helper functions ----
return_text_csv <- function(path) {
    readr::read_csv(
        path,
        col_types = readr::cols(.default = "c"),
        na = character()
    ) |>
        dplyr::mutate(gtin = stringr::str_pad(gtin, 14, pad = "0"))
}

return_compound_code <- function(has_compound, evidence_type) {
    dplyr::case_when(
        has_compound != "TRUE" ~ "no",
        evidence_type == "assay" ~ "yes_assay",
        .default = "yes_label"
    )
}

return_claim_values <- function(record_df) {
    record_df |>
        dplyr::transmute(
            gtin,
            barcode = "TRUE",
            kratom = dplyr::if_else(status == "not_kratom", "FALSE", "TRUE"),
            oh7 = contains_7oh,
            pi = contains_pseudoindoxyl,
            form = product_form,
            code_oh7 = return_compound_code(contains_7oh, evidence_type),
            code_pi = return_compound_code(
                contains_pseudoindoxyl,
                evidence_type
            )
        )
}

return_latest_rows <- function(df, ...) {
    df |>
        dplyr::arrange(dplyr::desc(graded_at), dplyr::desc(file)) |>
        dplyr::distinct(..., .keep_all = TRUE)
}

flag_rule_met <- function(rule, choices, sites) {
    if (rule == "every_row") {
        return(length(choices) > 0 && all(choices == "does_not_count"))
    }
    n_sites <- dplyr::n_distinct(sites[choices == "supports"])
    if (rule == "two_sites") {
        return(n_sites >= 2)
    }
    n_sites >= 1
}

return_suppressed <- function(gtin_df, store_df) {
    suppressed <- gtin_df$gtin[
        gtin_df$units < SUPPRESSION$min_units |
            gtin_df$n_stores < SUPPRESSION$min_stores
    ]
    cell_member_df <- PARTITIONS |>
        purrr::imap(function(cols, i) {
            gtin_df |>
                dplyr::filter(status == "verified") |>
                tidyr::unite("cell", dplyr::all_of(cols), sep = "|") |>
                dplyr::transmute(gtin, units, cell = sprintf("%s:%s", i, cell))
        }) |>
        purrr::list_rbind() |>
        dplyr::mutate(n_cell = dplyr::n(), .by = cell)

    repeat {
        withheld_df <- dplyr::filter(cell_member_df, gtin %in% suppressed)
        failing_df <- withheld_df |>
            dplyr::summarize(units = sum(units), .by = cell) |>
            dplyr::left_join(
                withheld_df |>
                    dplyr::inner_join(
                        dplyr::select(store_df, gtin, store_key),
                        by = "gtin",
                        relationship = "many-to-many"
                    ) |>
                    dplyr::summarize(
                        n_stores = dplyr::n_distinct(store_key),
                        .by = cell
                    ),
                by = "cell"
            ) |>
            dplyr::filter(
                units < SUPPRESSION$min_units |
                    dplyr::coalesce(n_stores, 0L) < SUPPRESSION$min_stores
            )
        added <- cell_member_df |>
            dplyr::semi_join(failing_df, by = "cell") |>
            dplyr::filter(!(gtin %in% suppressed)) |>
            dplyr::arrange(n_cell, units, gtin) |>
            dplyr::pull(gtin)
        if (length(added) == 0) {
            break
        }
        suppressed <- c(suppressed, added[1])
    }
    suppressed
}

return_parquet_tbl <- function(con, path) {
    query <- sprintf("SELECT * FROM read_parquet('%s')", path)

    dplyr::tbl(con, dbplyr::sql(query))
}

## Infrastructure ----
fs::dir_create(here::here("data"))

con <- DBI::dbConnect(duckdb::duckdb())

purrr::walk(DUCKDB_PRAGMAS, function(x) {
    DBI::dbExecute(con, x)
})

## Data ----
final_df <- return_text_csv(VERIFICATION_PATH) |>
    dplyr::filter(status %in% TABLE_STATUSES)
pre_review_df <- return_text_csv(PRE_REVIEW_PATH)
claims_df <- return_text_csv(CLAIMS_PATH)
rows_df <- return_text_csv(CLAIM_ROWS_PATH)
sources_df <- return_text_csv(SOURCES_PATH)
hash_df <- return_text_csv(HASHES_PATH)
input_df <- readr::read_csv(
    INPUTS_PATH,
    col_types = readr::cols(.default = "c")
)
classification_df <- return_text_csv(CLASSIFICATION_PATH) |>
    dplyr::filter(is_validated == "TRUE")

changed_inputs <- input_df$path[
    purrr::map_chr(here::here(input_df$path), function(p) {
        digest::digest(file = p, algo = "sha256")
    }) != input_df$sha256
]
if (length(changed_inputs) > 0) {
    stop(sprintf(
        "%s changed since the review app was built. Rebuild it first.",
        paste(changed_inputs, collapse = ", ")
    ))
}

grades_df <- fs::dir_ls(EXPORTS_DIR, glob = "*.csv") |>
    sort() |>
    purrr::map(function(f) {
        dplyr::mutate(return_text_csv(f), file = fs::path_file(f))
    }) |>
    purrr::list_rbind() |>
    dplyr::mutate(grader = stringr::str_to_upper(stringr::str_trim(grader)))
unknown_graders <- setdiff(unique(grades_df$grader), GRADERS)
if (length(unknown_graders) > 0) {
    stop(sprintf(
        "Grader ID(s) %s in %s; exports use the anonymous IDs %s.",
        paste(unknown_graders, collapse = ", "),
        EXPORTS_DIR,
        paste(GRADERS, collapse = ", ")
    ))
}

## Grades ----
fresh_df <- grades_df |>
    dplyr::inner_join(
        dplyr::select(hash_df, gtin, current_hash = record_hash),
        by = "gtin"
    ) |>
    dplyr::filter(record_hash == current_hash)

choice_df <- fresh_df |>
    dplyr::filter(backup != "") |>
    dplyr::semi_join(rows_df, by = c("gtin", "item", "backup")) |>
    return_latest_rows(grader, gtin, item, backup) |>
    dplyr::select(grader, gtin, item, backup, choice = verdict)

override_df <- fresh_df |>
    dplyr::filter(backup == "") |>
    return_latest_rows(grader, gtin, item) |>
    dplyr::filter(verdict != "") |>
    dplyr::select(grader, gtin, item)

## Confirmed claims ----
page_df <- rows_df |>
    dplyr::inner_join(claims_df, by = c("gtin", "item")) |>
    dplyr::left_join(dplyr::select(sources_df, backup, site), by = "backup") |>
    dplyr::mutate(confirming = CONFIRMING_CHOICES[rule])

confirmed_df <- tidyr::expand_grid(
    dplyr::filter(claims_df, rule != SETTLED_RULE),
    grader = GRADERS
) |>
    dplyr::select(gtin, item, rule, grader) |>
    dplyr::left_join(
        dplyr::select(page_df, gtin, item, backup, site),
        by = c("gtin", "item"),
        relationship = "many-to-many"
    ) |>
    dplyr::left_join(choice_df, by = c("grader", "gtin", "item", "backup")) |>
    dplyr::mutate(choice = dplyr::coalesce(choice, "")) |>
    dplyr::summarize(
        is_met = flag_rule_met(dplyr::first(rule), choice, site),
        .by = c(grader, gtin, item)
    ) |>
    dplyr::anti_join(override_df, by = c("grader", "gtin", "item")) |>
    dplyr::filter(is_met) |>
    dplyr::select(grader, gtin, item)

## Units and stores per barcode ----
excluded_stores_tbl <- return_parquet_tbl(con, STORES_INFO_GLOB) |>
    dplyr::filter(STATE %in% EXCLUDED_JURISDICTIONS) |>
    dplyr::transmute(store_key = dbplyr::sql("CAST(STORE_ID AS BIGINT)"))

duckdb::duckdb_register(con, "table_gtins", dplyr::select(final_df, gtin))
store_df <- return_parquet_tbl(con, SHARD_GLOB) |>
    dplyr::filter(
        grouping_id == 1,
        !is.na(target_gtin),
        month_key >= START_DATE,
        month_key <= END_DATE
    ) |>
    dplyr::anti_join(excluded_stores_tbl, by = "store_key") |>
    dplyr::mutate(gtin = dbplyr::sql("lpad(target_gtin, 14, '0')")) |>
    dplyr::semi_join(dplyr::tbl(con, "table_gtins"), by = "gtin") |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        .by = c(gtin, store_key)
    ) |>
    dplyr::collect() |>
    dplyr::mutate(units = as.numeric(units))

gtin_df <- final_df |>
    dplyr::select(gtin, status) |>
    dplyr::left_join(
        dplyr::summarize(
            store_df,
            units = sum(units),
            n_stores = dplyr::n(),
            .by = gtin
        ),
        by = "gtin"
    ) |>
    dplyr::mutate(
        units = dplyr::coalesce(units, 0),
        n_stores = dplyr::coalesce(n_stores, 0L)
    ) |>
    dplyr::left_join(
        dplyr::select(
            classification_df,
            gtin,
            product_form,
            flavor_status,
            dplyr::all_of(FLAGS_7OH)
        ),
        by = "gtin"
    ) |>
    dplyr::mutate(all = "all")

suppressed <- return_suppressed(gtin_df, store_df)
units_df <- gtin_df |>
    dplyr::transmute(
        gtin,
        n_units_sold = dplyr::if_else(
            gtin %in% suppressed,
            NA_integer_,
            as.integer(round(units))
        )
    )

## Claim values ----
final_claims_df <- return_claim_values(final_df)

value_df <- final_claims_df |>
    tidyr::pivot_longer(
        c(barcode, kratom, oh7, pi, form),
        names_to = "item",
        values_to = "claim_value"
    )
changed_df <- dplyr::bind_rows(
    final_df |>
        dplyr::select(gtin, product_form) |>
        dplyr::inner_join(
            dplyr::select(pre_review_df, gtin, pre = product_form),
            by = "gtin"
        ) |>
        dplyr::filter(product_form != pre) |>
        dplyr::transmute(gtin, item = "form"),
    final_claims_df |>
        dplyr::select(gtin, code_oh7, code_pi) |>
        dplyr::inner_join(
            return_claim_values(pre_review_df) |>
                dplyr::select(gtin, pre_oh7 = code_oh7, pre_pi = code_pi),
            by = "gtin"
        ) |>
        dplyr::reframe(
            item = c("oh7", "pi")[c(code_oh7 != pre_oh7, code_pi != pre_pi)],
            .by = gtin
        )
)

## Source rows ----
credit_df <- choice_df |>
    dplyr::inner_join(
        dplyr::select(page_df, gtin, item, backup, confirming),
        by = c("gtin", "item", "backup")
    ) |>
    dplyr::filter(choice == confirming) |>
    dplyr::semi_join(confirmed_df, by = c("grader", "gtin", "item"))

source_row_df <- page_df |>
    dplyr::semi_join(final_df, by = "gtin") |>
    dplyr::anti_join(changed_df, by = c("gtin", "item")) |>
    dplyr::anti_join(
        dplyr::filter(choice_df, choice %in% REJECTING_CHOICES),
        by = c("gtin", "item", "backup")
    ) |>
    dplyr::left_join(
        dplyr::summarize(
            credit_df,
            human_verified = dplyr::n_distinct(grader),
            .by = c(gtin, item, backup)
        ),
        by = c("gtin", "item", "backup")
    ) |>
    dplyr::filter(
        rule == "every_row" | agent_view == "supports" | !is.na(human_verified)
    ) |>
    dplyr::left_join(
        dplyr::select(sources_df, backup, url, accessed_date),
        by = "backup"
    ) |>
    dplyr::transmute(
        gtin,
        item,
        rule,
        source_url = url,
        accessed_date,
        local_source = backup,
        quote,
        product_quote = dplyr::if_else(item == "barcode", product_quote, ""),
        human_verified
    )

sourceless_df <- dplyr::bind_rows(
    claims_df |>
        dplyr::filter(rule == SETTLED_RULE) |>
        dplyr::select(gtin, item, rule),
    changed_df |>
        dplyr::mutate(rule = CHANGED_RULE)
) |>
    dplyr::semi_join(final_df, by = "gtin")

claim_df <- dplyr::bind_rows(source_row_df, sourceless_df) |>
    dplyr::left_join(
        dplyr::summarize(
            confirmed_df,
            claim_human_verified = dplyr::n_distinct(grader),
            .by = c(gtin, item)
        ),
        by = c("gtin", "item")
    ) |>
    dplyr::mutate(
        claim_human_verified = dplyr::if_else(
            rule %in% c(SETTLED_RULE, CHANGED_RULE),
            NA_integer_,
            claim_human_verified
        )
    ) |>
    dplyr::left_join(value_df, by = c("gtin", "item")) |>
    dplyr::left_join(
        dplyr::select(
            final_df,
            gtin,
            name = matched_product,
            status,
            record_evidence = evidence_type
        ),
        by = "gtin"
    ) |>
    dplyr::left_join(units_df, by = "gtin") |>
    dplyr::mutate(
        evidence_type = dplyr::if_else(
            item %in% c("oh7", "pi") & claim_value == "TRUE",
            record_evidence,
            ""
        ),
        claim = factor(CLAIM_NAMES[item], levels = unname(CLAIM_NAMES))
    ) |>
    dplyr::arrange(gtin, claim, local_source) |>
    dplyr::transmute(
        gtin,
        name,
        status,
        n_units_sold,
        claim = as.character(claim),
        claim_value,
        evidence_type,
        rule,
        claim_human_verified,
        source_url,
        accessed_date,
        local_source,
        quote,
        product_quote,
        human_verified
    )

## Clean up ----
DBI::dbDisconnect(con, shutdown = TRUE)

## Save ----
readr::write_csv(claim_df, PRIVATE_OUT_PATH, na = "")

claim_df |>
    dplyr::mutate(
        dplyr::across(
            c(quote, product_quote),
            function(x) {
                if (PRIVATE_PATTERN == "") {
                    return(x)
                }
                dplyr::if_else(
                    stringr::str_detect(x, PRIVATE_PATTERN),
                    PRIVATE_TEXT,
                    x
                )
            }
        )
    ) |>
    dplyr::select(-n_units_sold) |>
    readr::write_csv(OUT_PATH, na = "")
