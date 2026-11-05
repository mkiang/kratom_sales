## 05_apply_verification.R ----
##
## Check verification file. Used for analytic data and summary stats. 
##
## Inputs:
##    - data_private/coding/candidate_gtins.csv
##    - data_private/coding/verified_gtins.csv
## Outputs:
##    - data_private/coding/sku_classification.csv
##    - data_private/coding/verification_log.csv
##    - data/classification_summary.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)

## Constants ----
CONFIG_PATH <- here::here("config.yml")
VERIFICATION <- config::get("verification", file = CONFIG_PATH)
VERIFICATION_PATH <- here::here(VERIFICATION$file)
CODING_DIR <- here::here("data_private", "coding")
CANDIDATES_PATH <- here::here(CODING_DIR, "candidate_gtins.csv")
CLASSIFICATION_PATH <- here::here(CODING_DIR, "sku_classification.csv")
LOG_PATH <- here::here(CODING_DIR, "verification_log.csv")
SUMMARY_PATH <- here::here("data", "classification_summary.csv")
REQUIRED_COLUMNS <- c(
    "gtin",
    "contains_7oh",
    "contains_pseudoindoxyl",
    "product_form"
)
PRODUCT_FORMS <- c(
    "capsule",
    "tablet",
    "powder",
    "drink",
    "liquid_shot",
    "unknown"
)
VERIFIED_STATUS <- "verified"
LABEL_EVIDENCE <- "label_or_listing"
ASSAY_EVIDENCE <- "assay"
OPTIONAL_DEFAULTS <- c(status = VERIFIED_STATUS, 
                       evidence_type = LABEL_EVIDENCE)
EXCLUSION_REASONS <- c(
    not_kratom = "not kratom-related",
    single_source = "fewer than two content sources",
    not_confirmed_on_review = "not confirmed by two independent reviewers"
)
NO_PUBLIC_PAGE <- "no public page with the identical barcode"
TRUE_VALUES <- c("true", "t", "1", "yes", "y")
FALSE_VALUES <- c("false", "f", "0", "no", "n")
OUTPUT_COLUMNS <- c(
    "gtin",
    "brand",
    "manufacturer",
    "product_description",
    "product_type",
    "sub_product_type",
    "category",
    "subcategory",
    "product_form",
    "flavor_status",
    "is_validated",
    "exclusion_reason",
    "is_7oh_or_pseudoindoxyl",
    "is_7oh",
    "is_7oh_or_pseudoindoxyl_any_evidence",
    "is_concentrated_7oh_label",
    "is_7oh_or_pseudoindoxyl_label",
    "is_concentrated_7oh_brand",
    "evidence_class",
    "matched_rule_ids",
    "matched_fields",
    "registry_sources",
    "registry_entities",
    "sibling_seed"
)

## Infrastructure ----
fs::dir_create(here::here("data"))

## Helper functions ----
recode_flag <- function(x) {
    key <- x |>
        stringr::str_trim() |>
        stringr::str_to_lower()

    dplyr::case_when(
        key %in% TRUE_VALUES ~ TRUE,
        key %in% FALSE_VALUES ~ FALSE,
        .default = NA
    )
}

return_log_rows <- function(df, flag, field, action) {
    df |>
        dplyr::filter({{ flag }}) |>
        dplyr::transmute(
            input_row,
            gtin = gtin_input,
            column = field,
            value = .data[[field]],
            action = action
        )
}

## Data ----
candidate_df <- readr::read_csv(
    CANDIDATES_PATH,
    col_types = readr::cols(.default = "c"),
    na = "NA",
    trim_ws = FALSE
)

## Processing ----
if (VERIFICATION$use) {
    raw_df <- readr::read_csv(
        VERIFICATION_PATH,
        col_types = readr::cols(.default = "c"),
        na = character(),
        trim_ws = FALSE
    )

    for (field in setdiff(names(OPTIONAL_DEFAULTS), names(raw_df))) {
        raw_df[[field]] <- OPTIONAL_DEFAULTS[[field]]
    }

    raw_df <- raw_df |>
        dplyr::select(dplyr::all_of(
            c(REQUIRED_COLUMNS, names(OPTIONAL_DEFAULTS))
        ))

    input_df <- raw_df |>
        dplyr::mutate(
            input_row = dplyr::row_number(),
            gtin_input = gtin,
            gtin = gtin |>
                stringr::str_trim() |>
                stringr::str_pad(14, pad = "0"),
            status = status |>
                stringr::str_trim() |>
                stringr::str_to_lower(),
            status = dplyr::if_else(
                status == "",
                OPTIONAL_DEFAULTS[["status"]],
                status
            ),
            evidence_type = evidence_type |>
                stringr::str_trim() |>
                stringr::str_to_lower(),
            evidence_type = dplyr::if_else(
                evidence_type == "",
                OPTIONAL_DEFAULTS[["evidence_type"]],
                evidence_type
            ),
            form_key = product_form |>
                stringr::str_trim() |>
                stringr::str_to_lower(),
            has_7oh = recode_flag(contains_7oh),
            has_pseudoindoxyl = recode_flag(contains_pseudoindoxyl),
            is_barcode = stringr::str_detect(gtin, "^[0-9]{14}$"),
            is_candidate = gtin %in% candidate_df$gtin,
            is_duplicate = duplicated(gtin),
            is_known_status = status %in%
                c(VERIFIED_STATUS, names(EXCLUSION_REASONS)),
            is_kept = is_barcode & is_candidate & !is_duplicate &
                is_known_status,
            is_verified_kept = is_kept & status == VERIFIED_STATUS
        )

    log_df <- dplyr::bind_rows(
        return_log_rows(
            input_df,
            !is_barcode,
            "gtin",
            "dropped: not a barcode"
        ),
        return_log_rows(
            input_df,
            is_barcode & !is_candidate,
            "gtin",
            "dropped: not a candidate barcode"
        ),
        return_log_rows(
            input_df,
            is_barcode & is_candidate & is_duplicate,
            "gtin",
            "dropped: repeats the barcode of an earlier row"
        ),
        return_log_rows(
            input_df,
            !is_known_status,
            "status",
            "dropped: status not recognized"
        ),
        return_log_rows(
            input_df,
            is_verified_kept & is.na(has_7oh),
            "contains_7oh",
            "read as FALSE"
        ),
        return_log_rows(
            input_df,
            is_verified_kept & is.na(has_pseudoindoxyl),
            "contains_pseudoindoxyl",
            "read as FALSE"
        ),
        return_log_rows(
            input_df,
            is_verified_kept & !(form_key %in% PRODUCT_FORMS),
            "product_form",
            "read as unknown"
        ),
        return_log_rows(
            input_df,
            is_verified_kept &
                !(evidence_type %in% c(LABEL_EVIDENCE, ASSAY_EVIDENCE)),
            "evidence_type",
            "read as assay"
        )
    )

    verification_df <- input_df |>
        dplyr::filter(is_kept) |>
        dplyr::transmute(
            gtin,
            status,
            verified_form = dplyr::if_else(
                form_key %in% PRODUCT_FORMS,
                form_key,
                "unknown"
            ),
            has_7oh = dplyr::coalesce(has_7oh, FALSE),
            has_pseudoindoxyl = dplyr::coalesce(has_pseudoindoxyl, FALSE),
            is_label_evidence = evidence_type == LABEL_EVIDENCE
        )

    classification_df <- candidate_df |>
        dplyr::left_join(verification_df, by = "gtin") |>
        dplyr::mutate(
            is_validated = dplyr::coalesce(status == VERIFIED_STATUS, FALSE),
            exclusion_reason = dplyr::case_when(
                is_validated ~ NA_character_,
                is.na(status) ~ NO_PUBLIC_PAGE,
                .default = unname(EXCLUSION_REASONS[status])
            ),
            product_form = dplyr::coalesce(
                verified_form,
                pdi_text_product_form
            ),
            is_7oh = dplyr::coalesce(has_7oh & is_label_evidence, FALSE),
            is_7oh_or_pseudoindoxyl = dplyr::coalesce(
                (has_7oh | has_pseudoindoxyl) & is_label_evidence,
                FALSE
            ),
            is_7oh_or_pseudoindoxyl_any_evidence = dplyr::coalesce(
                has_7oh | has_pseudoindoxyl,
                FALSE
            )
        )
} else {
    log_df <- tibble::tibble(
        input_row = integer(),
        gtin = character(),
        column = character(),
        value = character(),
        action = character()
    )

    classification_df <- candidate_df |>
        dplyr::mutate(
            is_validated = TRUE,
            exclusion_reason = NA_character_,
            product_form = pdi_text_product_form,
            is_7oh = as.logical(is_concentrated_7oh_label),
            is_7oh_or_pseudoindoxyl = as.logical(
                is_7oh_or_pseudoindoxyl_label
            ),
            is_7oh_or_pseudoindoxyl_any_evidence = is_7oh_or_pseudoindoxyl
        )
}

## Shareable counts by evidence class
summary_df <- classification_df |>
    dplyr::summarize(
        n_barcodes = dplyr::n(),
        n_validated = sum(is_validated),
        .by = evidence_class
    ) |>
    dplyr::arrange(evidence_class)

## Save ----
readr::write_csv(
    dplyr::select(classification_df, dplyr::all_of(OUTPUT_COLUMNS)),
    CLASSIFICATION_PATH
)
readr::write_csv(log_df, LOG_PATH)
readr::write_csv(summary_df, SUMMARY_PATH)
