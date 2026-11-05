## 10_calculate_sample_flow.R ----
##
## Calculate counts for the sample-flow diagram and describe the extract.
##
## Inputs:
##    - data_private/derived/panel_store_month.parquet
##    - data_private/derived/panel_store_month_subcategory.parquet
##    - data_private/derived/panel_gtin_month_panelwide.parquet
##    - data_private/coding/sku_classification.csv
##    - data_private/dewey_raw/reference/master_gtin/*.snappy.parquet
##    - data_private/dewey_raw/reference/stores_info/*.snappy.parquet
## Outputs:
##    - data/sample_flow.csv
##    - data/extract_summary.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(DBI)
library(duckdb)
library(dbplyr)

## Constants ----
DERIVED_DIR <- here::here("data_private", "derived")
STORE_MONTH_PATH <- here::here(DERIVED_DIR, "panel_store_month.parquet")
GTIN_MONTH_PATH <- here::here(
    DERIVED_DIR,
    "panel_gtin_month_panelwide.parquet"
)
SUBCATEGORY_PATH <- here::here(
    DERIVED_DIR,
    "panel_store_month_subcategory.parquet"
)
CLASSIFICATION_PATH <- here::here(
    "data_private",
    "coding",
    "sku_classification.csv"
)
MASTER_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "reference",
    "master_gtin",
    "*.parquet"
)
STORES_INFO_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "reference",
    "stores_info",
    "*.parquet"
)
FLOW_PATH <- here::here("data", "sample_flow.csv")
EXTRACT_PATH <- here::here("data", "extract_summary.csv")
CONFIG_PATH <- here::here("config.yml")
START_DATE <- as.Date(config::get("start_date", file = CONFIG_PATH))
END_DATE <- as.Date(config::get("end_date", file = CONFIG_PATH))
EXCLUDED_JURISDICTIONS <- unlist(
    config::get("excluded_jurisdictions", file = CONFIG_PATH)
)
MEMORY_LIMIT <- config::get("memory_limit", file = CONFIG_PATH)
FLAG_7OH <- sprintf("is_%s", config::get("definition_7oh", file = CONFIG_PATH))
IDENTIFIED_SCAN_KEY <- "GTIN"
KRATOM_SKU_GROUPS <- "kratom"
CANDIDATE_SKU_GROUPS <- c("kratom", "kratom_unvalidated")
EXCLUSION_REASONS <- c(
    "not kratom-related",
    "fewer than two content sources",
    "not confirmed by two independent reviewers",
    "no public page with the identical barcode"
)
FUEL_CATEGORY <- "FUEL"
NON_STATE_JURISDICTIONS <- c("DC", "PR")
SMALL_CHAIN_SIZE <- 10
NON_MERCHANDISE_CATEGORIES <- c(
    "FUEL",
    "LOTTERY",
    "SERVICES",
    "MONEY ORDER",
    "PAYMENT",
    "CARDS",
    "LICENSE",
    "COUPON",
    "DISCOUNT"
)
DUCKDB_PRAGMAS <- c(
    sprintf("SET memory_limit = '%s'", MEMORY_LIMIT),
    sprintf("SET temp_directory = '%s'", tempdir())
)

## Infrastructure ----
fs::dir_create(here::here("data"))
con <- DBI::dbConnect(duckdb::duckdb())
purrr::walk(DUCKDB_PRAGMAS, function(x) {
    DBI::dbExecute(con, x)
})

## Helper functions ----
return_parquet_tbl <- function(con, path) {
    query <- sprintf("SELECT * FROM read_parquet('%s')", path)

    dplyr::tbl(con, dbplyr::sql(query))
}

calculate_store_months <- function(panel_tbl) {
    panel_tbl |>
        dplyr::distinct(store_key, month_key) |>
        dplyr::count() |>
        dplyr::collect() |>
        dplyr::pull(n)
}

return_row <- function(
    step,
    kind,
    label,
    units,
    parent_units = NA_real_,
    months = NA_integer_,
    stores = NA_integer_,
    store_months = NA_integer_,
    barcodes = NA_integer_
) {
    tibble::tibble(
        step = step,
        kind = kind,
        label = label,
        units = units,
        parent_units = parent_units,
        months = as.integer(months),
        stores = as.integer(stores),
        store_months = as.integer(store_months),
        barcodes = as.integer(barcodes)
    )
}

## Data ----
store_month_tbl <- return_parquet_tbl(con, STORE_MONTH_PATH) |>
    dplyr::rename(is_7oh_subset = dplyr::all_of(FLAG_7OH))
subcategory_tbl <- return_parquet_tbl(con, SUBCATEGORY_PATH)
gtin_month_tbl <- return_parquet_tbl(con, GTIN_MONTH_PATH)
master_tbl <- return_parquet_tbl(con, MASTER_GLOB)
stores_info_tbl <- return_parquet_tbl(con, STORES_INFO_GLOB)

classification_df <- readr::read_csv(
    CLASSIFICATION_PATH,
    show_col_types = FALSE,
    col_types = readr::cols(gtin = readr::col_character())
) |>
    dplyr::select(
        gtin,
        is_validated,
        exclusion_reason,
        is_7oh_subset = dplyr::all_of(FLAG_7OH)
    )

DBI::dbWriteTable(con, "classification", classification_df, overwrite = TRUE)
classification_tbl <- dplyr::tbl(con, "classification")

## Extract as delivered ----
delivered_df <- store_month_tbl |>
    dplyr::summarize(
        records = sum(n_rows, na.rm = TRUE),
        units = sum(quantity, na.rm = TRUE),
        months = dplyr::n_distinct(month_key, na.rm = TRUE),
        stores = dplyr::n_distinct(store_key, na.rm = TRUE)
    ) |>
    dplyr::collect()

## Window and area ----
excluded_stores_tbl <- stores_info_tbl |>
    dplyr::filter(STATE %in% EXCLUDED_JURISDICTIONS) |>
    dplyr::transmute(store_key = dbplyr::sql("CAST(STORE_ID AS BIGINT)"))

in_window_tbl <- store_month_tbl |>
    dplyr::filter(month_key >= START_DATE, month_key <= END_DATE)

window_tbl <- in_window_tbl |>
    dplyr::anti_join(excluded_stores_tbl, by = "store_key")

excluded_area_df <- in_window_tbl |>
    dplyr::semi_join(excluded_stores_tbl, by = "store_key") |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        stores = dplyr::n_distinct(store_key, na.rm = TRUE)
    ) |>
    dplyr::collect()

window_df <- window_tbl |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        months = dplyr::n_distinct(month_key, na.rm = TRUE),
        stores = dplyr::n_distinct(store_key, na.rm = TRUE)
    ) |>
    dplyr::collect()

window_store_months <- calculate_store_months(window_tbl)

dropped_df <- store_month_tbl |>
    dplyr::filter(month_key < START_DATE | month_key > END_DATE) |>
    dplyr::mutate(
        side = dplyr::if_else(month_key < START_DATE, "before", "after")
    ) |>
    dplyr::group_by(side) |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        months = dplyr::n_distinct(month_key, na.rm = TRUE),
        .groups = "drop"
    ) |>
    dplyr::collect()

dropped_store_months_df <- store_month_tbl |>
    dplyr::filter(month_key < START_DATE | month_key > END_DATE) |>
    dplyr::mutate(
        side = dplyr::if_else(month_key < START_DATE, "before", "after")
    ) |>
    dplyr::distinct(side, store_key, month_key) |>
    dplyr::count(side) |>
    dplyr::collect()

store_profile_df <- window_tbl |>
    dplyr::distinct(store_key) |>
    dplyr::left_join(
        stores_info_tbl |>
            dplyr::transmute(
                store_key = dbplyr::sql("CAST(STORE_ID AS BIGINT)"),
                state = STATE,
                chain_size = CHAIN_SIZE
            ),
        by = "store_key"
    ) |>
    dplyr::summarize(
        stores_with_record = sum(
            dplyr::if_else(is.na(state), 0, 1),
            na.rm = TRUE
        ),
        n_states = dplyr::n_distinct(
            dplyr::if_else(state %in% NON_STATE_JURISDICTIONS, NA, state),
            na.rm = TRUE
        ),
        stores_single_store = sum(
            dplyr::if_else(chain_size == 1, 1, 0),
            na.rm = TRUE
        ),
        stores_small_chain = sum(
            dplyr::if_else(chain_size <= SMALL_CHAIN_SIZE, 1, 0),
            na.rm = TRUE
        ),
        max_chain_size = max(chain_size, na.rm = TRUE)
    ) |>
    dplyr::collect()

return_dropped <- function(which_side, column) {
    if (column == "store_months") {
        dropped_store_months_df$n[dropped_store_months_df$side == which_side]
    } else {
        dropped_df[[column]][dropped_df$side == which_side]
    }
}

## Non-merchandise ----
window_subcategory_tbl <- subcategory_tbl |>
    dplyr::filter(month_key >= START_DATE, month_key <= END_DATE) |>
    dplyr::anti_join(excluded_stores_tbl, by = "store_key")

return_category_units <- function(categories) {
    window_subcategory_tbl |>
        dplyr::filter(category_key %in% categories) |>
        dplyr::summarize(units = sum(quantity, na.rm = TRUE)) |>
        dplyr::collect() |>
        dplyr::pull(units)
}

gasoline_units <- return_category_units(FUEL_CATEGORY)
non_merchandise_units <- return_category_units(NON_MERCHANDISE_CATEGORIES)

merchandise_tbl <- window_subcategory_tbl |>
    dplyr::filter(
        is.na(category_key) | !category_key %in% NON_MERCHANDISE_CATEGORIES
    )

merchandise_df <- merchandise_tbl |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        stores = dplyr::n_distinct(store_key, na.rm = TRUE)
    ) |>
    dplyr::collect()

merchandise_store_months <- calculate_store_months(merchandise_tbl)

department_key_units <- merchandise_tbl |>
    dplyr::filter(scan_key == "NONSCAN") |>
    dplyr::summarize(units = sum(quantity, na.rm = TRUE)) |>
    dplyr::collect() |>
    dplyr::pull(units)

## Product identity at the register ----
by_scan_df <- window_tbl |>
    dplyr::group_by(scan_key) |>
    dplyr::summarize(units = sum(quantity, na.rm = TRUE), .groups = "drop") |>
    dplyr::collect()

return_scan_units <- function(key) {
    sum(by_scan_df$units[by_scan_df$scan_key == key])
}

store_months_by_scan_df <- window_tbl |>
    dplyr::distinct(scan_key, store_key, month_key) |>
    dplyr::count(scan_key) |>
    dplyr::collect()

return_scan_store_months <- function(key) {
    store_months_by_scan_df$n[store_months_by_scan_df$scan_key == key]
}

scanned_units <- return_scan_units(IDENTIFIED_SCAN_KEY)
unidentified_units <- merchandise_df$units - scanned_units
other_scan_units <- unidentified_units -
    department_key_units -
    return_scan_units("PLU")

## Barcode-scanned sales ----
## Barcode-month rows include the excluded stores.
scanned_df <- gtin_month_tbl |>
    dplyr::filter(
        month_key >= START_DATE,
        month_key <= END_DATE,
        !is.na(gtin_all)
    ) |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        master_units = sum(
            dplyr::if_else(in_master, quantity, 0),
            na.rm = TRUE
        ),
        barcodes = dplyr::n_distinct(gtin_all, na.rm = TRUE)
    ) |>
    dplyr::collect()

master_gtins <- master_tbl |>
    dplyr::summarize(n = dplyr::n_distinct(GTIN, na.rm = TRUE)) |>
    dplyr::collect() |>
    dplyr::pull(n)

candidate_df <- gtin_month_tbl |>
    dplyr::filter(month_key >= START_DATE, month_key <= END_DATE) |>
    dplyr::inner_join(classification_tbl, by = c("gtin_all" = "gtin")) |>
    dplyr::group_by(is_validated, exclusion_reason, is_7oh_subset) |>
    dplyr::summarize(
        units = sum(quantity, na.rm = TRUE),
        barcodes = dplyr::n_distinct(gtin_all, na.rm = TRUE),
        .groups = "drop"
    ) |>
    dplyr::collect()

kratom_df <- candidate_df |>
    dplyr::filter(is_validated) |>
    dplyr::summarize(
        units = sum(units),
        barcodes = sum(barcodes),
        .by = is_7oh_subset
    )

unvalidated_df <- candidate_df |>
    dplyr::filter(!is_validated) |>
    dplyr::summarize(barcodes = sum(barcodes), .by = exclusion_reason)

return_unvalidated_barcodes <- function(match_reason) {
    is_reason <- unvalidated_df$exclusion_reason == match_reason

    sum(unvalidated_df$barcodes[is_reason])
}

candidate_stores <- window_tbl |>
    dplyr::filter(sku_group %in% CANDIDATE_SKU_GROUPS) |>
    dplyr::summarize(stores = dplyr::n_distinct(store_key, na.rm = TRUE)) |>
    dplyr::collect() |>
    dplyr::pull(stores)

candidate_store_months <- window_tbl |>
    dplyr::filter(sku_group %in% CANDIDATE_SKU_GROUPS) |>
    calculate_store_months()

kratom_stores <- window_tbl |>
    dplyr::filter(sku_group %in% KRATOM_SKU_GROUPS) |>
    dplyr::summarize(stores = dplyr::n_distinct(store_key, na.rm = TRUE)) |>
    dplyr::collect() |>
    dplyr::pull(stores)

kratom_store_months <- window_tbl |>
    dplyr::filter(sku_group %in% KRATOM_SKU_GROUPS) |>
    calculate_store_months()

kratom_store_months_df <- window_tbl |>
    dplyr::filter(sku_group %in% KRATOM_SKU_GROUPS) |>
    dplyr::distinct(is_7oh_subset, store_key, month_key) |>
    dplyr::count(is_7oh_subset) |>
    dplyr::collect()

return_kratom_store_months <- function(flag) {
    kratom_store_months_df$n[kratom_store_months_df$is_7oh_subset == flag]
}

kratom_units <- sum(kratom_df$units)
kratom_barcodes <- sum(kratom_df$barcodes)
candidate_units <- sum(candidate_df$units)
candidate_barcodes <- sum(candidate_df$barcodes)

return_kratom <- function(flag, column) {
    kratom_df[[column]][kratom_df$is_7oh_subset == flag]
}

## Flow table ----
flow_df <- dplyr::bind_rows(
    return_row(
        1,
        "stage",
        "All point-of-sale records, January 2016 through July 2026",
        delivered_df$units,
        months = delivered_df$months,
        stores = delivered_df$stores
    ),
    return_row(
        2,
        "exclusion_total",
        "Outside the period or area of interest",
        delivered_df$units - window_df$units,
        parent_units = delivered_df$units,
        months = delivered_df$months - window_df$months
    ),
    return_row(
        2,
        "exclusion_reason",
        "final month incomplete, July 1 to 22, 2026",
        return_dropped("after", "units"),
        parent_units = delivered_df$units,
        months = return_dropped("after", "months")
    ),
    return_row(
        2,
        "exclusion_reason",
        "before July 2016, too sparse to form a series",
        return_dropped("before", "units"),
        parent_units = delivered_df$units,
        months = return_dropped("before", "months")
    ),
    return_row(
        2,
        "exclusion_reason",
        "stores outside the 50 states and the District of Columbia",
        excluded_area_df$units,
        parent_units = delivered_df$units,
        stores = excluded_area_df$stores
    ),
    return_row(
        3,
        "stage",
        "Panel within the period of interest",
        window_df$units,
        months = window_df$months,
        stores = window_df$stores,
        store_months = window_store_months
    ),
    return_row(
        4,
        "exclusion_total",
        "Non-merchandise sales",
        non_merchandise_units,
        parent_units = window_df$units
    ),
    return_row(
        4,
        "exclusion_reason",
        "gasoline, dispensed in gallons at the pump",
        gasoline_units,
        parent_units = window_df$units
    ),
    return_row(
        4,
        "exclusion_reason",
        "all other, including lottery, money orders, gift cards and services",
        non_merchandise_units - gasoline_units,
        parent_units = window_df$units
    ),
    return_row(
        5,
        "stage",
        "Merchandise units",
        merchandise_df$units,
        parent_units = window_df$units,
        stores = merchandise_df$stores,
        store_months = merchandise_store_months
    ),
    return_row(
        6,
        "exclusion_total",
        "No product identifier",
        unidentified_units,
        parent_units = merchandise_df$units
    ),
    return_row(
        6,
        "exclusion_reason",
        "generic department key",
        department_key_units,
        parent_units = merchandise_df$units
    ),
    return_row(
        6,
        "exclusion_reason",
        "price look-up code",
        return_scan_units("PLU"),
        parent_units = merchandise_df$units
    ),
    return_row(
        6,
        "exclusion_reason",
        "barcode unreadable",
        other_scan_units,
        parent_units = merchandise_df$units
    ),
    return_row(
        7,
        "stage",
        "Units with a barcode identifier",
        scanned_units,
        parent_units = merchandise_df$units,
        store_months = return_scan_store_months(IDENTIFIED_SCAN_KEY),
        barcodes = scanned_df$barcodes
    ),
    return_row(
        8,
        "exclusion_total",
        "Barcode is not a kratom-related product",
        scanned_units - candidate_units,
        parent_units = scanned_units,
        barcodes = scanned_df$barcodes - candidate_barcodes
    ),
    return_row(
        9,
        "stage",
        "Candidate kratom-related products",
        candidate_units,
        parent_units = scanned_units,
        stores = candidate_stores,
        store_months = candidate_store_months,
        barcodes = candidate_barcodes
    ),
    return_row(
        10,
        "exclusion_total",
        "Not verified",
        candidate_units - kratom_units,
        parent_units = candidate_units,
        barcodes = candidate_barcodes - kratom_barcodes
    ),
    purrr::map(EXCLUSION_REASONS, function(reason) {
        return_row(
            10,
            "exclusion_reason",
            reason,
            NA_real_,
            barcodes = return_unvalidated_barcodes(reason)
        )
    }) |>
        purrr::list_rbind(),
    return_row(
        11,
        "stage",
        "Final analytic sample of kratom-related sales",
        kratom_units,
        parent_units = candidate_units,
        stores = kratom_stores,
        store_months = kratom_store_months,
        barcodes = kratom_barcodes
    ),
    return_row(
        12,
        "split",
        "7-OH products",
        return_kratom(TRUE, "units"),
        parent_units = kratom_units,
        store_months = return_kratom_store_months(TRUE),
        barcodes = return_kratom(TRUE, "barcodes")
    ),
    return_row(
        12,
        "split",
        "All other kratom-related products",
        return_kratom(FALSE, "units"),
        parent_units = kratom_units,
        store_months = return_kratom_store_months(FALSE),
        barcodes = return_kratom(FALSE, "barcodes")
    )
)

## Extract summary ----
extract_df <- tibble::tibble(
    source_records = delivered_df$records,
    master_gtins = master_gtins,
    master_units = scanned_df$master_units,
    stores_with_record = store_profile_df$stores_with_record,
    n_states = store_profile_df$n_states,
    perc_stores_single_store = 100 * store_profile_df$stores_single_store /
        window_df$stores,
    perc_stores_small_chain = 100 * store_profile_df$stores_small_chain /
        window_df$stores,
    max_chain_size = store_profile_df$max_chain_size
)

## Clean up ----
DBI::dbDisconnect(con, shutdown = TRUE)

## Save ----
readr::write_csv(flow_df, FLOW_PATH)
readr::write_csv(extract_df, EXTRACT_PATH)
