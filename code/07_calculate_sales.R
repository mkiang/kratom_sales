## 07_calculate_sales.R ----
##
## Calculate sales measures for the main results and sensitivity analyses.
##
## Inputs:
##    - data_private/derived/panel_store_month.parquet
##    - data_private/dewey_raw/reference/stores_info/*.snappy.parquet
##    - data_private/derived/panel_gtin_month_panelwide.parquet
##    - data_private/coding/sku_classification.csv
## Outputs:
##    - data/estimands_long.csv
##    - data/growth_by_year.csv
##    - data/7oh_definition_sensitivity.csv
##    - data/product_form_by_year.csv
##    - data/product_form_summary.csv
##    - data/product_flavor_summary.csv
##    - data/all_candidates_sensitivity.csv
##    - data/all_candidates_7oh_timing.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(duckdb)
library(dbplyr)
library(DBI)
library(lubridate)

## Constants ----
CONFIG_PATH <- here::here("config.yml")
MEMORY_LIMIT <- config::get("memory_limit", file = CONFIG_PATH)
START_DATE <- as.Date(config::get("start_date", file = CONFIG_PATH))
END_DATE <- as.Date(config::get("end_date", file = CONFIG_PATH))
EXCLUDED_JURISDICTIONS <- unlist(
    config::get("excluded_jurisdictions", file = CONFIG_PATH)
)
SIX_MONTH_YEARS <- c(2016, 2026)    ## CHANGE THIS IF YOU EXTEND DATA
CANDIDATE_GROUPS <- c("kratom", "kratom_unvalidated")
FLAG_7OH <- sprintf("is_%s", config::get("definition_7oh", file = CONFIG_PATH))
DEFINITIONS_7OH <- c(
    "7oh_or_pseudoindoxyl" = "is_7oh_or_pseudoindoxyl",
    "7oh" = "is_7oh",
    "7oh_named_in_description" = "is_concentrated_7oh_label",
    "7oh_or_pseudoindoxyl_named_in_description" =
        "is_7oh_or_pseudoindoxyl_label",
    "brand_level" = "is_concentrated_7oh_brand"
)
DERIVED_DIR <- here::here("data_private", "derived")
STORE_MONTH_PATH <- here::here(DERIVED_DIR, "panel_store_month.parquet")
GTIN_MONTH_PATH <- here::here(
    DERIVED_DIR,
    "panel_gtin_month_panelwide.parquet"
)
STORES_INFO_GLOB <- here::here(
    "data_private",
    "dewey_raw",
    "reference",
    "stores_info",
    "*.parquet"
)
CLASSIFICATION_PATH <- here::here(
    "data_private",
    "coding",
    "sku_classification.csv"
)
ESTIMANDS_PATH <- here::here("data", "estimands_long.csv")
GROWTH_BY_YEAR_PATH <- here::here("data", "growth_by_year.csv")
SENSITIVITY_PATH <- here::here("data", "7oh_definition_sensitivity.csv")
FORM_BY_YEAR_PATH <- here::here("data", "product_form_by_year.csv")
FORM_SUMMARY_PATH <- here::here("data", "product_form_summary.csv")
FLAVOR_SUMMARY_PATH <- here::here("data", "product_flavor_summary.csv")
ALL_CANDIDATES_PATH <- here::here("data", "all_candidates_sensitivity.csv")
ALL_CANDIDATES_7OH_PATH <- here::here("data", "all_candidates_7oh_timing.csv")
DUCKDB_PRAGMAS <- c(
    sprintf("SET memory_limit = '%s'", MEMORY_LIMIT),
    sprintf("SET temp_directory = '%s'", tempdir()),
    "SET preserve_insertion_order = false"
)

## Helper functions ----
return_panel_tbl <- function(con, path) {
    query <- sprintf("SELECT * FROM read_parquet('%s')", path)

    dplyr::tbl(con, dbplyr::sql(query))
}

return_n_products <- function(df) {
    df |>
        dplyr::mutate(calendar_year = lubridate::year(month_key)) |>
        dplyr::summarize(
            units = sum(units, na.rm = TRUE),
            .by = c(calendar_year, gtin_all)
        ) |>
        dplyr::filter(units > 0) |>
        dplyr::summarize(
            n_products = dplyr::n_distinct(gtin_all),
            .by = calendar_year
        )
}

return_periods <- function(df) {
    dplyr::bind_rows(
        dplyr::mutate(
            df,
            period_type = "year",
            period = format(month_key, "%Y")
        ),
        df |>
            dplyr::filter(lubridate::month(month_key) <= 6) |>
            dplyr::mutate(
                period_type = "january_to_june",
                period = format(month_key, "%Y")
            )
    )
}

## Infrastructure ----
fs::dir_create(here::here("data"))

con <- DBI::dbConnect(duckdb::duckdb())

purrr::walk(DUCKDB_PRAGMAS, function(x) {
    DBI::dbExecute(con, x)
})

## Store-month measures ----
excluded_stores_tbl <- return_panel_tbl(con, STORES_INFO_GLOB) |>
    dplyr::filter(STATE %in% EXCLUDED_JURISDICTIONS) |>
    dplyr::transmute(store_key = dbplyr::sql("CAST(STORE_ID AS BIGINT)"))

store_month_df <- return_panel_tbl(con, STORE_MONTH_PATH) |>
    dplyr::filter(month_key >= START_DATE, month_key <= END_DATE) |>
    dplyr::anti_join(excluded_stores_tbl, by = "store_key") |>
    dplyr::rename(is_7oh_subset = dplyr::all_of(FLAG_7OH)) |>
    dplyr::group_by(store_key, month_key) |>
    dplyr::summarize(
        units_kratom = sum(
            dplyr::if_else(sku_group == "kratom", quantity, 0),
            na.rm = TRUE
        ),
        units_7oh = sum(
            dplyr::if_else(is_7oh_subset & sku_group == "kratom", quantity, 0),
            na.rm = TRUE
        ),
        units_kratom_all = sum(
            dplyr::if_else(sku_group %in% CANDIDATE_GROUPS, quantity, 0),
            na.rm = TRUE
        ),
        units_7oh_all = sum(
            dplyr::if_else(
                is_7oh_subset & sku_group %in% CANDIDATE_GROUPS,
                quantity,
                0
            ),
            na.rm = TRUE
        ),
        .groups = "drop"
    ) |>
    dplyr::collect() |>
    dplyr::mutate(
        reporting = 1L,
        carrying = as.integer(units_kratom > 0),
        carrying_all = as.integer(units_kratom_all > 0)
    )

## Kratom units by product and month ----
classification_df <- readr::read_csv(
    CLASSIFICATION_PATH,
    show_col_types = FALSE,
    col_types = readr::cols(gtin = readr::col_character())
)
candidate_gtin <- classification_df$gtin
universe_gtin <- classification_df$gtin[classification_df$is_validated]

candidate_gtin_month_df <- return_panel_tbl(con, GTIN_MONTH_PATH) |>
    dplyr::filter(
        month_key >= START_DATE,
        month_key <= END_DATE,
        gtin_all %in% candidate_gtin
    ) |>
    dplyr::group_by(gtin_all, month_key) |>
    dplyr::summarize(units = sum(quantity, na.rm = TRUE), .groups = "drop") |>
    dplyr::collect()

DBI::dbDisconnect(con, shutdown = TRUE)

gtin_month_df <- dplyr::filter(
    candidate_gtin_month_df,
    gtin_all %in% universe_gtin
)

## Distinct kratom products with sales, per year ----
n_products_df <- return_n_products(gtin_month_df)

## Monthly totals ----
monthly_df <- store_month_df |>
    dplyr::group_by(month_key) |>
    dplyr::summarize(
        units_kratom = sum(units_kratom),
        units_7oh = sum(units_7oh),
        reporting = sum(reporting),
        carrying = sum(carrying),
        .groups = "drop"
    ) |>
    dplyr::mutate(stratum_value = as.character(month_key))

## The three monthly estimands ----
estimands_df <- dplyr::bind_rows(
    monthly_df |>
        dplyr::transmute(
            measure = "kratom_units_per_rsm",
            stratum = "month",
            stratum_value,
            variant = "primary",
            numerator = units_kratom,
            denominator = reporting,
            estimate = units_kratom / reporting
        ),
    monthly_df |>
        dplyr::transmute(
            measure = "kratom_carrying_per100rsm",
            stratum = "month",
            stratum_value,
            variant = "primary",
            numerator = carrying,
            denominator = reporting,
            estimate = 100 * carrying / reporting
        ),
    monthly_df |>
        dplyr::transmute(
            measure = "7oh_perc_kratom_units",
            stratum = "month",
            stratum_value,
            variant = "primary",
            numerator = units_7oh,
            denominator = units_kratom,
            estimate = dplyr::if_else(
                units_kratom > 0,
                100 * units_7oh / units_kratom,
                NA_real_
            )
        )
)

## The annual table ----
growth_by_year_df <- store_month_df |>
    dplyr::mutate(calendar_year = lubridate::year(month_key)) |>
    dplyr::group_by(calendar_year) |>
    dplyr::summarize(
        kratom_units = sum(units_kratom),
        reporting_store_months = sum(reporting),
        carrying_store_months = sum(carrying),
        units_7oh = sum(units_7oh),
        .groups = "drop"
    ) |>
    dplyr::mutate(
        rate = kratom_units / reporting_store_months,
        selling_per_100 = 100 * carrying_store_months / reporting_store_months,
        units_where_sold = kratom_units / carrying_store_months,
        perc_7oh_kratom_units = 100 * units_7oh / kratom_units,
        is_partial_year = calendar_year %in% SIX_MONTH_YEARS
    ) |>
    dplyr::left_join(n_products_df, by = "calendar_year") |>
    dplyr::arrange(calendar_year)

## The 7-OH share under each definition of a 7-OH product ----
## January to June matches the six-month 2026 to the same months of 2025.
definition_names_df <- tibble::enframe(
    DEFINITIONS_7OH,
    name = "definition",
    value = "flag"
)

definition_df <- classification_df |>
    dplyr::select(gtin, dplyr::all_of(unname(DEFINITIONS_7OH))) |>
    tidyr::pivot_longer(
        -gtin,
        names_to = "flag",
        values_to = "is_7oh_subset"
    ) |>
    dplyr::left_join(definition_names_df, by = "flag") |>
    dplyr::mutate(is_7oh_subset = dplyr::coalesce(is_7oh_subset, FALSE))

definition_gtin_month_df <- gtin_month_df |>
    dplyr::inner_join(
        definition_df,
        by = c("gtin_all" = "gtin"),
        relationship = "many-to-many"
    )

sensitivity_df <- dplyr::bind_rows(
    dplyr::mutate(
        definition_gtin_month_df,
        period_type = "month",
        period = format(month_key, "%Y-%m")
    ),
    return_periods(definition_gtin_month_df)
) |>
    dplyr::summarize(
        units_7oh = sum(units[is_7oh_subset], na.rm = TRUE),
        units_kratom = sum(units, na.rm = TRUE),
        n_products_7oh = dplyr::n_distinct(
            gtin_all[is_7oh_subset & units > 0]
        ),
        .by = c(definition, period_type, period)
    ) |>
    dplyr::mutate(
        perc_7oh_kratom_units = dplyr::if_else(
            units_kratom > 0,
            100 * units_7oh / units_kratom,
            NA_real_
        ),
        definition = factor(
            definition,
            levels = definition_names_df$definition
        )
    ) |>
    dplyr::arrange(definition, period_type, period)

## Kratom units by product form and flavor ----
attribute_gtin_year_df <- gtin_month_df |>
    dplyr::mutate(calendar_year = lubridate::year(month_key)) |>
    dplyr::summarize(
        units = sum(units, na.rm = TRUE),
        .by = c(calendar_year, gtin_all)
    ) |>
    dplyr::inner_join(
        dplyr::select(
            classification_df,
            gtin,
            product_form,
            flavor_status,
            is_7oh_subset = dplyr::all_of(FLAG_7OH)
        ),
        by = c("gtin_all" = "gtin")
    ) |>
    dplyr::mutate(units_7oh = dplyr::if_else(is_7oh_subset, units, 0))

form_by_year_df <- attribute_gtin_year_df |>
    dplyr::summarize(
        n_products = sum(units > 0),
        units = sum(units),
        units_7oh = sum(units_7oh),
        .by = c(calendar_year, product_form)
    ) |>
    tidyr::complete(
        calendar_year,
        product_form,
        fill = list(n_products = 0L, units = 0, units_7oh = 0)
    ) |>
    dplyr::left_join(
        dplyr::select(
            growth_by_year_df,
            calendar_year,
            reporting_store_months
        ),
        by = "calendar_year"
    ) |>
    dplyr::mutate(units_per_rsm = units / reporting_store_months) |>
    dplyr::mutate(
        perc_kratom_units = 100 * units / sum(units),
        .by = calendar_year
    ) |>
    dplyr::mutate(
        perc_7oh_form_units = dplyr::if_else(
            units > 0,
            100 * units_7oh / units,
            NA_real_
        ),
        is_partial_year = calendar_year %in% SIX_MONTH_YEARS
    ) |>
    dplyr::arrange(calendar_year, product_form)

form_summary_df <- attribute_gtin_year_df |>
    dplyr::summarize(
        units = sum(units),
        units_7oh = sum(units_7oh),
        .by = c(gtin_all, product_form)
    ) |>
    dplyr::summarize(
        n_products = sum(units > 0),
        n_products_7oh = sum(units_7oh > 0),
        units = sum(units),
        units_7oh = sum(units_7oh),
        .by = product_form
    ) |>
    dplyr::mutate(
        perc_kratom_units = 100 * units / sum(units),
        perc_7oh_units = 100 * units_7oh / sum(units_7oh)
    ) |>
    dplyr::arrange(product_form)

flavor_summary_df <- attribute_gtin_year_df |>
    dplyr::summarize(
        units = sum(units),
        .by = c(gtin_all, product_form, flavor_status)
    ) |>
    dplyr::summarize(
        n_products = sum(units > 0),
        units = sum(units),
        .by = c(product_form, flavor_status)
    ) |>
    dplyr::mutate(
        perc_form_units = 100 * units / sum(units),
        .by = product_form
    ) |>
    dplyr::mutate(perc_kratom_units = 100 * units / sum(units)) |>
    dplyr::arrange(product_form, flavor_status)

## The main measures for every candidate barcode
universe_month_df <- dplyr::bind_rows(
    dplyr::transmute(
        store_month_df,
        universe = "validated",
        month_key,
        units = units_kratom,
        units_7oh,
        reporting,
        carrying
    ),
    dplyr::transmute(
        store_month_df,
        universe = "all_candidates",
        month_key,
        units = units_kratom_all,
        units_7oh = units_7oh_all,
        reporting,
        carrying = carrying_all
    )
)

universe_products_df <- dplyr::bind_rows(
    dplyr::mutate(n_products_df, universe = "validated"),
    dplyr::mutate(
        return_n_products(candidate_gtin_month_df),
        universe = "all_candidates"
    )
) |>
    dplyr::transmute(
        universe,
        period_type = "year",
        period = as.character(calendar_year),
        n_products
    )

unvalidated_sellers_df <- candidate_gtin_month_df |>
    dplyr::filter(!gtin_all %in% universe_gtin) |>
    return_periods() |>
    dplyr::summarize(
        units = sum(units, na.rm = TRUE),
        .by = c(period_type, period, gtin_all)
    ) |>
    dplyr::filter(units > 0) |>
    dplyr::summarize(
        n_unvalidated = dplyr::n_distinct(gtin_all),
        .by = c(period_type, period)
    )

candidates_df <- universe_month_df |>
    return_periods() |>
    dplyr::summarize(
        kratom_units = sum(units),
        units_7oh = sum(units_7oh),
        reporting_store_months = sum(reporting),
        carrying_store_months = sum(carrying),
        .by = c(universe, period_type, period)
    ) |>
    dplyr::left_join(
        unvalidated_sellers_df,
        by = c("period_type", "period")
    ) |>
    dplyr::filter(dplyr::coalesce(n_unvalidated, 0L) != 1L) |>
    dplyr::select(-n_unvalidated) |>
    dplyr::left_join(
        universe_products_df,
        by = c("universe", "period_type", "period")
    ) |>
    dplyr::mutate(
        rate = kratom_units / reporting_store_months,
        selling_per_100 = 100 * carrying_store_months / reporting_store_months,
        units_where_sold = dplyr::if_else(
            carrying_store_months > 0,
            kratom_units / carrying_store_months,
            NA_real_
        ),
        perc_7oh_kratom_units = dplyr::if_else(
            kratom_units > 0,
            100 * units_7oh / kratom_units,
            NA_real_
        )
    ) |>
    dplyr::arrange(universe, period_type, period)

## Timing of the monthly 7-OH share in each universe ----
candidates_7oh_df <- universe_month_df |>
    dplyr::summarize(
        units = sum(units),
        units_7oh = sum(units_7oh),
        .by = c(universe, month_key)
    ) |>
    dplyr::filter(units > 0) |>
    dplyr::mutate(perc_7oh_kratom_units = 100 * units_7oh / units) |>
    dplyr::arrange(universe, month_key) |>
    dplyr::summarize(
        first_7oh_month = format(min(month_key[units_7oh > 0]), "%Y-%m"),
        peak_7oh_month = format(
            month_key[which.max(perc_7oh_kratom_units)],
            "%Y-%m"
        ),
        peak_perc_7oh_kratom_units = max(perc_7oh_kratom_units),
        last_month = format(max(month_key), "%Y-%m"),
        last_perc_7oh_kratom_units = perc_7oh_kratom_units[
            which.max(month_key)
        ],
        .by = universe
    )

## Save ----
readr::write_csv(estimands_df, ESTIMANDS_PATH)
readr::write_csv(growth_by_year_df, GROWTH_BY_YEAR_PATH)
readr::write_csv(sensitivity_df, SENSITIVITY_PATH)
readr::write_csv(form_by_year_df, FORM_BY_YEAR_PATH)
readr::write_csv(form_summary_df, FORM_SUMMARY_PATH)
readr::write_csv(flavor_summary_df, FLAVOR_SUMMARY_PATH)
readr::write_csv(candidates_df, ALL_CANDIDATES_PATH)
readr::write_csv(candidates_7oh_df, ALL_CANDIDATES_7OH_PATH)
