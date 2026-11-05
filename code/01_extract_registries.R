## 01_extract_registries.R ----
##
## Gets all the brands/product names from other sources or PDFs. Sometimes,
## by hand. Also keeps track of all sources.
##
## Inputs:
##    - data_raw/registry_snapshots/wv_registered_kratom_products.pdf
##    - data_raw/registry_snapshots/hill_2025_product_catalog.csv
##    - data_raw/registry_snapshots/fda_warning_letters/*.html
##    - lit/loparco_2026_hbr.pdf
## Outputs:
##    - data/kratom_registries.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(pdftools)
library(rvest)

## Constants ----
SNAPSHOT_DIR <- here::here("data_raw", "registry_snapshots")
WV_PATH <- here::here(SNAPSHOT_DIR, "wv_registered_kratom_products.pdf")
HILL_PATH <- here::here(SNAPSHOT_DIR, "hill_2025_product_catalog.csv")
FDA_DIR <- here::here(SNAPSHOT_DIR, "fda_warning_letters")
OUT_PATH <- here::here("data", "kratom_registries.csv")
SOURCE_WV <- "wv_2026_08"
SOURCE_HILL <- "hill_2025"
SOURCE_FDA <- "fda_2025_06"
SOURCE_LOPARCO <- "loparco_2026"

SOURCES <- list(
    wv_2026_08 = list(
        citation = paste(
            "West Virginia Department of Agriculture. Registered Kratom",
            "Products, version 08/03/2026. 416 registered products naming 35",
            "brands and 31 manufacturers."
        ),
        url = paste0(
            "https://agriculture.wv.gov/wp-content/uploads/",
            "Registered-Kratom-Products.pdf"
        ),
        file = "data_raw/registry_snapshots/wv_registered_kratom_products.pdf",
        coverage = "West Virginia, as of 2026-08-03"
    ),
    hill_2025 = list(
        citation = paste(
            "Hill K, Boyer EW, Grundmann O, Smith KE. De facto opioids:",
            "Characterization of novel 7-hydroxymitragynine and mitragynine",
            "pseudoindoxyl product marketing. Drug Alcohol Depend.",
            "2025;272:112701. doi:10.1016/j.drugalcdep.2025.112701.",
            "PMID 40373645."
        ),
        url = "https://doi.org/10.1016/j.drugalcdep.2025.112701",
        file = "data_raw/registry_snapshots/hill_2025_product_catalog.csv",
        coverage = "US online vendors, 2024-09-01 to 2025-02-28, 304 products"
    ),
    fda_2025_06 = list(
        citation = paste(
            "US Food and Drug Administration. Warning letters to seven firms",
            "marketing 7-hydroxymitragynine products, all dated 2025-06-25.",
            "The 2025-07-15 date in circulation is the press announcement."
        ),
        url = paste0(
            "https://www.fda.gov/news-events/press-announcements/",
            "fda-issues-warning-letters-firms-marketing-products-",
            "containing-7-hydroxymitragynine"
        ),
        file = "data_raw/registry_snapshots/fda_warning_letters/",
        coverage = "Seven firms, letters dated 2025-06-25"
    ),
    loparco_2026 = list(
        citation = paste(
            "LoParco CR, et al. Kratom brands in vape shops across the US.",
            "Health Behavior Research. 2026;9(1):Article 10. PMID 42445841.",
            "Table 1."
        ),
        url = "https://journals.newprairiepress.org/hbr/article/id/21124/",
        file = "lit/loparco_2026_hbr.pdf",
        coverage = paste(
            "US vape shops, 2023-11-01 to 2023-12-31, 26 brands named by at",
            "least 5 of 153 retailers"
        )
    )
)

## LoParco et al. 2026, Health Behavior Research 9(1), Table 1. Brands listed
## by at least 5 of 153 retailers that named any brand, from a Nov/Dec 2023
## telephone census of US vape shops. Transcribed by hand.
LOPARCO_BRANDS <- c(
    "OPMS",
    "Remarkable Herb",
    "MIT 45",
    "Krave",
    "Earth Kratom",
    "Whole Herb",
    "Club 13",
    "Bumblebee",
    "Hush",
    "Njoy",
    "Klarity",
    "Kratom Company",
    "MaxxOut",
    "Choice",
    "Happy Hippo",
    "Just Kratom",
    "Sembuh",
    "Third Eye",
    "1836",
    "Donuts",
    "Kratom Gorilla",
    "MIT Therapy",
    "Safari",
    "Kraken",
    "Pastel Cartel",
    "Professor Whyte's"
)

## Infrastructure ----
fs::dir_create(here::here("data"))

## Helper functions ----

## Fold registry text to plain ASCII
##
## Note: The omega characters are visually identical but two different
## unicodes! Replacements here are necessary.
recode_entity_name <- function(x) {
    x |>
        stringr::str_replace_all("[\\u2126\\u03a9]", "O") |>
        stringr::str_replace_all("[\\u2018\\u2019\\u02bc]", "'") |>
        stringr::str_replace_all("[\\u201c\\u201d]", "\"") |>
        stringr::str_replace_all("[\\u2013\\u2014\\u2212]", "-") |>
        stringr::str_replace_all("[\\u00a0\\u2007\\u202f]", " ") |>
        stringr::str_squish()
}

## Read the West Virginia registered-products table
return_wv_registry <- function(path) {
    lines <- pdftools::pdf_text(path) |>
        stringr::str_split("\n") |>
        unlist() |>
        stringr::str_remove("^\\s*\\d+\\s") |>
        stringr::str_trim()

    is_non_product_line <- lines == "" |
        stringr::str_detect(lines, "^A\\s+B\\s+C\\s*$") |
        stringr::str_detect(lines, "Registered Kratom Products") |
        stringr::str_detect(lines, "Manufacturer Name")

    fields <- stringr::str_split(lines[!is_non_product_line], "\\s{2,}")
    fields <- fields[lengths(fields) == 3]

    tibble::tibble(
        manufacturer = purrr::map_chr(fields, 1),
        product = purrr::map_chr(fields, 2),
        brand = purrr::map_chr(fields, 3)
    )
}

## Read the firm named in one FDA warning letter
return_fda_firm <- function(path) {
    title <- rvest::read_html(path) |>
        rvest::html_element("title") |>
        rvest::html_text2()

    stringr::str_remove(title, "\\s+-\\s+\\d{4,}\\s+-\\s+.*$")
}

## Split an FDA addressee
return_fda_entities <- function(addressee) {
    parts <- stringr::str_split_1(
        addressee,
        stringr::regex("\\s+d/?b/?a\\s+", ignore_case = TRUE)
    )

    trade_names <- parts[-1] |>
        stringr::str_split(
            stringr::regex(",|\\s+or\\s+", ignore_case = TRUE)
        ) |>
        unlist() |>
        stringr::str_squish()

    trade_names <- trade_names[nzchar(trade_names)]

    tibble::tibble(
        entity_name = c(parts[1], trade_names),
        entity_type = c("manufacturer", rep("brand", length(trade_names)))
    )
}

## Data ----
wv_df <- return_wv_registry(WV_PATH)

hill_df <- readr::read_csv(
    HILL_PATH,
    show_col_types = FALSE,
    name_repair = "minimal"
)

fda_files <- fs::dir_ls(FDA_DIR, glob = "*.html")

## Processing ----
## West Virginia licenses products and has both brand and manufacturer
wv_entities_df <- dplyr::bind_rows(
    tibble::tibble(
        entity_name = wv_df$brand,
        entity_type = "brand"
    ),
    tibble::tibble(
        entity_name = wv_df$manufacturer,
        entity_type = "manufacturer"
    )
) |>
    dplyr::mutate(source_id = SOURCE_WV)

## Hill catalogs online 7-OH and pseudoindoxyl products
hill_entities_df <- tibble::tibble(
    entity_name = hill_df[["Brand Name"]],
    entity_type = "brand",
    source_id = SOURCE_HILL
)

fda_entities_df <- unname(fda_files) |>
    purrr::map(function(path) {
        return_fda_entities(return_fda_firm(path))
    }) |>
    purrr::list_rbind() |>
    dplyr::mutate(source_id = SOURCE_FDA)

loparco_entities_df <- tibble::tibble(
    entity_name = LOPARCO_BRANDS,
    entity_type = "brand",
    source_id = SOURCE_LOPARCO
)

registries_df <- dplyr::bind_rows(
    wv_entities_df,
    hill_entities_df,
    fda_entities_df,
    loparco_entities_df
) |>
    dplyr::mutate(entity_name = recode_entity_name(entity_name)) |>
    dplyr::filter(
        !is.na(entity_name),
        entity_name != "",
        !stringr::str_detect(entity_name, "^(N/?A|None)$")
    ) |>
    dplyr::distinct(entity_name, entity_type, source_id) |>
    dplyr::arrange(source_id, entity_type, entity_name)

## Save ----
readr::write_csv(registries_df, OUT_PATH)
