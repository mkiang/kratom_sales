## 02_pull_reference_tables.R ----
##
## Download Dewey reference tables with the vintage of the extract recorded
## because they get updated fairly regularly.
##
## Inputs:
##    - code/secrets.R 
## Outputs:
##    - data_private/dewey_raw/reference/<table>/*.snappy.parquet
##    - data_private/manifests/reference_manifest.csv
##    - data_private/dewey_digest_reference.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
source(here::here("code", "utils.R"))
source(here::here("code", "secrets.R"))

## Constants ----
REFERENCE_TABLES <- c(
    master_gtin = DEWEY_MASTER_GTIN,
    stores_info = DEWEY_STORES_INFO
)
RAW_DIR <- here::here("data_private", "dewey_raw", "reference")
MANIFEST_PATH <- here::here(
    "data_private",
    "manifests",
    "reference_manifest.csv"
)
DIGEST_PATH <- here::here("data_private", "dewey_digest_reference.csv")

## Infrastructure ----
fs::dir_create(fs::path_dir(MANIFEST_PATH))
fs::dir_create(fs::path_dir(DIGEST_PATH))

## Helper functions ----
pull_reference_table <- function(endpoint, api_key, table_name, dest_dir) {
    manifest_df <- get_dewey_manifest(endpoint, api_key, table_name)

    manifest_df |>
        dplyr::select(link, file_name, file_size_bytes) |>
        purrr::pwalk(function(link, file_name, file_size_bytes) {
            dest <- fs::path(dest_dir, file_name)
            is_current <- fs::file_exists(dest) &&
                as.numeric(fs::file_size(dest)) == file_size_bytes

            if (!is_current) {
                download_dewey_file(link, dest, file_size_bytes)
            }
        })

    manifest_df
}

## Data ----
manifest_df <- REFERENCE_TABLES |>
    purrr::imap(function(endpoint, table_name) {
        pull_reference_table(
            endpoint,
            DEWEY_API_KEY,
            table_name,
            fs::path(RAW_DIR, table_name)
        )
    }) |>
    purrr::list_rbind()

## Processing ----
digest_df <- manifest_df |>
    dplyr::summarize(
        n_files = dplyr::n(),
        total_bytes = sum(file_size_bytes),
        min_partition_key = min(partition_key),
        max_partition_key = max(partition_key),
        retrieved_on = Sys.Date(),
        .by = table_name
    )

## Save ----
table_manifest_df <- dplyr::select(manifest_df, -link)
readr::write_csv(table_manifest_df, MANIFEST_PATH)
readr::write_csv(digest_df, DIGEST_PATH)
