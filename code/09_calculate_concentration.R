## 09_calculate_concentration.R ----
##
## Cumulative share of kratom units by product rank, by calendar year.
##
## Inputs:
##    - data_private/derived/panel_gtin_month_panelwide.parquet
##    - data_private/coding/sku_classification.csv
## Outputs:
##    - data/concentration_by_year.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(arrow)
library(lubridate)

## Constants ----
DERIVED_DIR <- here::here("data_private", "derived")
CODING_DIR <- here::here("data_private", "coding")
CLASSIFICATION_PATH <- here::here(CODING_DIR, "sku_classification.csv")
GTIN_MONTH_PATH <- here::here(
    DERIVED_DIR,
    "panel_gtin_month_panelwide.parquet"
)
OUT_PATH <- here::here("data", "concentration_by_year.csv")
CONFIG_PATH <- here::here("config.yml")

START_DATE <- as.Date(config::get("start_date", file = CONFIG_PATH))
END_DATE <- as.Date(config::get("end_date", file = CONFIG_PATH))

## Infrastructure ----
fs::dir_create(here::here("data"))

## Data ----
classification_df <- readr::read_csv(
    CLASSIFICATION_PATH,
    show_col_types = FALSE,
    col_types = readr::cols(gtin = readr::col_character())
)

universe_gtin <- classification_df |>
    dplyr::filter(is_validated) |>
    dplyr::pull(gtin)

annual_df <- arrow::open_dataset(GTIN_MONTH_PATH) |>
    dplyr::filter(
        month_key >= START_DATE,
        month_key <= END_DATE,
        gtin_all %in% universe_gtin
    ) |>
    dplyr::mutate(calendar_year = lubridate::year(month_key)) |>
    dplyr::group_by(calendar_year, gtin_all) |>
    dplyr::summarize(units = sum(quantity, na.rm = TRUE), .groups = "drop") |>
    dplyr::collect()

concentration_df <- annual_df |>
    dplyr::filter(units > 0) |>
    dplyr::arrange(calendar_year, dplyr::desc(units)) |>
    dplyr::mutate(
        product_rank = dplyr::row_number(),
        product_share = 100 * product_rank / dplyr::n(),
        share = 100 * units / sum(units),
        cumulative_share = cumsum(share),
        .by = calendar_year
    )

## Save ----
readr::write_csv(
    concentration_df |>
        dplyr::select(
            calendar_year,
            product_rank,
            product_share,
            units,
            share,
            cumulative_share
        ),
    OUT_PATH
)
