## 03_classify_skus.R ----
##
## The kratom SKU universe. This file goes through and identifies SKUs along
## with why I think they are kratom. Every candidate barcode is written out
## for external verification.
##
## Inputs:
##    - data_private/dewey_raw/reference/master_gtin/*.parquet
##    - data/kratom_registries.csv
## Outputs:
##    - data_private/coding/candidate_gtins.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(arrow)

## Constants ----
TEXT_FIELDS <- c(
    "BRAND",
    "PRODUCT_DESCRIPTION",
    "PRODUCT_TYPE",
    "SUB_PRODUCT_TYPE",
    "MANUFACTURER",
    "MANUFACTURER_PARENT"
)
MATCHABLE_FIELDS <- c(TEXT_FIELDS, "CATEGORY", "SUBCATEGORY")
SIBLING_SCOPE <- c(
    "Health & Beauty Care",
    "Packaged Beverages (Non-Alcoholic)"
)
OTHER_BOTANICAL <- "\\bkava\\b|kanna|blue lotus"
SOURCE_HILL <- "hill_2025"
LABEL_RULES_7OH <- c("CT05", "CT06")
SCHEDULED_COMPOUND_RULES <- c("CT03", "CT05", "CT06")
EVIDENCE_TYPES <- "chemical_term"
EXECUTED_TYPES <- c("chemical_term", "negative_exclusion", "blocklist")
REGISTRY_SCOPE <- "Health & Beauty Care"
REGISTRY_BRAND_FIELDS <- c("BRAND", "PRODUCT_DESCRIPTION")

## Vendor FLAVOR values that state no flavor, or name a product line rather
## than a flavor.
FLAVOR_NOT_STATED <- "^(tbd)?$"
FLAVOR_UNFLAVORED <- "^(unflavored|original|natural|classic)$"
FLAVOR_PRODUCT_LINE <- "^(gold|black|black liquid|blue|green|feel free|heat)$"

## Product form from the vendor's text, used when verification is off. First
## match wins, so "Kratom Extract Capsules" is a capsule, not a liquid.
FORM_RULES <- c(
    capsule = "capsule",
    tablet = "tablet|\\btabs?\\b|chewable",
    powder = "powder",
    drink = "seltzer|\\bcan\\b|tonic drink",
    liquid_shot = "shot|liquid|extract|concentrate|tonic|\\bml\\b|\\boz\\b"
)
MASTER_DIR <- here::here(
    "data_private",
    "dewey_raw",
    "reference",
    "master_gtin"
)
CANDIDATES_PATH <- here::here("data_private", "coding", "candidate_gtins.csv")
REGISTRIES_PATH <- here::here("data", "kratom_registries.csv")

## Infrastructure ----
fs::dir_create(fs::path_dir(CANDIDATES_PATH))

## Helper functions ----
recode_text_light <- function(x) {
    x |>
        tidyr::replace_na("") |>
        stringr::str_replace_all("[\\u2126\\u03a9\\u03c9]", "o")
}

recode_text_tokens <- function(x) {
    x |>
        recode_text_light() |>
        stringr::str_to_lower() |>
        stringr::str_replace_all("[^a-z0-9]", " ") |>
        stringr::str_squish()
}

recode_brand_key <- function(x) {
    x |>
        tidyr::replace_na("") |>
        stringr::str_to_lower() |>
        stringr::str_remove_all("[^a-z0-9]")
}

flag_pattern <- function(field_vec, pattern) {
    stringr::str_detect(field_vec, stringr::regex(pattern, ignore_case = TRUE))
}

flag_in_scope <- function(scope, category_vec, subcategory_vec) {
    if (is.na(scope) || scope == "any") {
        return(rep(TRUE, length(category_vec)))
    }

    tokens <- stringr::str_split_1(scope, stringr::fixed("|"))

    category_vec %in% tokens | subcategory_vec %in% tokens
}

flag_in_whitelist <- function(rule_df, category_vec) {
    values <- rule_df$pattern[rule_df$rule_type == "category_whitelist"]

    category_vec %in% values
}

return_type_rows <- function(rule_df, hits_df, type) {
    ids <- rule_df$rule_id[rule_df$rule_type == type]

    sort(unique(hits_df$row_id[hits_df$rule_id %in% ids]))
}

flag_token_subset <- function(field_tokens, entity_key) {
    parts <- stringr::str_split_1(entity_key, " ")

    parts |>
        purrr::map(function(part) {
            stringr::str_detect(field_tokens, sprintf("\\b%s\\b", part))
        }) |>
        purrr::reduce(`&`)
}

return_rule_hits <- function(
    rule_df,
    field_list,
    category_vec,
    subcategory_vec
) {
    rule_df |>
        dplyr::select(rule_id, pattern, match_fields, category_scope) |>
        purrr::pmap(function(rule_id, pattern, match_fields, category_scope) {
            fields <- if (match_fields == "all_text") {
                TEXT_FIELDS
            } else {
                stringr::str_split_1(match_fields, stringr::fixed("|"))
            }

            in_scope <- flag_in_scope(
                category_scope,
                category_vec,
                subcategory_vec
            )

            fields |>
                purrr::map(function(field) {
                    hit <- flag_pattern(field_list[[field]], pattern) &
                        in_scope

                    tibble::tibble(
                        row_id = which(hit),
                        rule_id = rule_id,
                        field = field
                    )
                }) |>
                purrr::list_rbind()
        }) |>
        purrr::list_rbind()
}

return_registry_hits <- function(
    registry_df,
    token_list,
    in_scope,
    brand_fields
) {
    field_map <- list(
        brand = brand_fields,
        manufacturer = c("MANUFACTURER", "MANUFACTURER_PARENT")
    )

    registry_df |>
        dplyr::select(entity_key, entity_type, source_id) |>
        purrr::pmap(function(entity_key, entity_type, source_id) {
            hit <- field_map[[entity_type]] |>
                purrr::map(function(field) {
                    flag_token_subset(token_list[[field]], entity_key)
                }) |>
                purrr::reduce(`|`)

            tibble::tibble(
                row_id = which(hit & in_scope),
                entity_key = entity_key,
                source_id = source_id
            )
        }) |>
        purrr::list_rbind()
}

recode_flavor <- function(flavor_vec) {
    flavor_key <- flavor_vec |>
        tidyr::replace_na("") |>
        stringr::str_to_lower() |>
        stringr::str_squish()

    dplyr::case_when(
        stringr::str_detect(flavor_key, FLAVOR_NOT_STATED) ~ "not_stated",
        stringr::str_detect(flavor_key, FLAVOR_UNFLAVORED) ~ "unflavored",
        stringr::str_detect(flavor_key, FLAVOR_PRODUCT_LINE) ~ "product_line",
        .default = "named_flavor"
    )
}

recode_form <- function(text_vec) {
    text_key <- text_vec |>
        tidyr::replace_na("") |>
        stringr::str_to_lower()

    names(FORM_RULES) |>
        purrr::reduce(
            function(form_vec, form) {
                hit <- is.na(form_vec) &
                    stringr::str_detect(text_key, FORM_RULES[[form]])
                dplyr::if_else(hit, form, form_vec)
            },
            .init = rep(NA_character_, length(text_key))
        ) |>
        tidyr::replace_na("unknown")
}

## Match rules ----
## Chemical terms: a hit in any product-text field is chemical evidence,
## subject to the category whitelist.
chemical_terms <- c(
    CT01 = "\\bkratom",
    CT02 = "mitragyn",
    CT03 = "\\bpseudoindoxyl",
    CT04 = "\\bspeciosa",
    CT05 = "7[- ?_/]?hydroxy",
    CT06 = "7[- ?_/]?oh\\b",
    CT07 = "\\balkaloid",
    CT09 = "\\bkraton"
)
chemical_df <- tibble::tibble(
    rule_id = names(chemical_terms),
    rule_type = "chemical_term",
    pattern = unname(chemical_terms),
    match_fields = "all_text",
    category_scope = "any"
)

## CT08: "MIT" is label shorthand for mitragynine (e.g. "45 mg MIT").
mit_df <- tibble::tibble(
    rule_id = "CT08",
    rule_type = "chemical_term",
    pattern = "\\bMIT\\b",
    match_fields = "all_text",
    category_scope = "Health & Beauty Care|Alternative Snacks"
)

## Category whitelist: a chemical hit only counts inside these categories.
whitelist_categories <- c(
    "Health & Beauty Care",
    "Packaged Beverages (Non-Alcoholic)",
    "Alternative Snacks",
    "Candy"
)
whitelist_df <- tibble::tibble(
    rule_id = sprintf("CW%02d", seq_along(whitelist_categories)),
    rule_type = "category_whitelist",
    pattern = whitelist_categories,
    match_fields = "CATEGORY",
    category_scope = NA_character_
)

## Negative exclusions: drop tobacco/nicotine/vape SKUs even when a term
## hits.
exclusion_df <- tibble::tribble(
    ~rule_id, ~pattern, ~match_fields, ~category_scope,
    "NX01", "Other Tobacco/Nicotine Products", "CATEGORY", NA,
    "NX02", "Vaping Products", "SUBCATEGORY", NA,
    "NX03", "disposable|cartridge|\\bvape\\b|\\bpod\\b", "PRODUCT_TYPE|SUB_PRODUCT_TYPE", NA
) |>
    dplyr::mutate(rule_type = "negative_exclusion", .after = rule_id)

## Blocklist: brand/description homographs dropped within a category scope
## (e.g. "Kraken" in Liquor).
blocklist_df <- tibble::tribble(
    ~rule_id, ~pattern, ~match_fields, ~category_scope,
    "BL01", "\\bKraken\\b", "BRAND", "Liquor",
    "BL02", "\\bRave\\b", "BRAND", "Cigarettes|Alternative Snacks",
    "BL03", "\\bDonuts\\b", "BRAND", "any",
    "BL04", "Tropic Thunder", "PRODUCT_DESCRIPTION", "Beer",
    "BL05", "\\bFloat\\b", "PRODUCT_DESCRIPTION", "Candy",
    "BL06", "\\bBlaze\\b", "PRODUCT_DESCRIPTION", "Other Tobacco/Nicotine Products",
    "BL07", "Simply 7|SMPL 7", "BRAND", "Salty Snacks|Alternative Snacks",
    "BL08", "\\bBackwoods\\b", "BRAND", "any",
    "BL09", "Lottery", "BRAND", "any",
    "BL10", "\\bohm\\b", "BRAND|PRODUCT_DESCRIPTION", "any",
    "BL11", "John Daly", "BRAND", "Liquor|General Merchandise|Other Tobacco/Nicotine Products",
    "BL12", "\\bKrave\\b", "BRAND", "Alternative Snacks|Smoking Cessation",
    "BL13", "Red Dawn", "PRODUCT_DESCRIPTION", "Packaged Beverages (Non-Alcoholic)",
    "BL14", "\\bHemp Bombs\\b", "BRAND", "Health & Beauty Care|Packaged Beverages (Non-Alcoholic)"
) |>
    dplyr::mutate(rule_type = "blocklist", .after = rule_id)

rules_df <- dplyr::bind_rows(
    chemical_df,
    mit_df,
    whitelist_df,
    exclusion_df,
    blocklist_df
) |>
    dplyr::select(rule_id, rule_type, pattern, match_fields, category_scope)

## Data ----
master_df <- arrow::open_dataset(MASTER_DIR) |>
    dplyr::collect()

registries_df <- readr::read_csv(REGISTRIES_PATH, show_col_types = FALSE)

## Processing ----
light_list <- MATCHABLE_FIELDS |>
    purrr::set_names() |>
    purrr::map(function(field) {
        recode_text_light(master_df[[field]])
    })

token_list <- TEXT_FIELDS |>
    purrr::set_names() |>
    purrr::map(function(field) {
        recode_text_tokens(master_df[[field]])
    })

category_vec <- tidyr::replace_na(master_df$CATEGORY, "")
subcategory_vec <- tidyr::replace_na(master_df$SUBCATEGORY, "")

executed_rules_df <- dplyr::filter(rules_df, rule_type %in% EXECUTED_TYPES)

rule_hits_df <- return_rule_hits(
    executed_rules_df,
    light_list,
    category_vec,
    subcategory_vec
)

n_row <- nrow(master_df)

in_whitelist <- flag_in_whitelist(rules_df, category_vec)

is_chemical <- seq_len(n_row) %in%
    return_type_rows(rules_df, rule_hits_df, "chemical_term") & in_whitelist
is_excluded <- seq_len(n_row) %in%
    return_type_rows(rules_df, rule_hits_df, "negative_exclusion")
is_blocked <- seq_len(n_row) %in%
    return_type_rows(rules_df, rule_hits_df, "blocklist")

registry_entities_df <- registries_df |>
    dplyr::mutate(entity_key = recode_text_tokens(entity_name)) |>
    dplyr::filter(entity_key != "") |>
    dplyr::distinct(entity_key, entity_type, source_id)

registry_hits_df <- return_registry_hits(
    registry_entities_df,
    token_list,
    category_vec %in% REGISTRY_SCOPE,
    REGISTRY_BRAND_FIELDS
)

is_registry <- seq_len(n_row) %in% registry_hits_df$row_id

is_seed <- (is_chemical | is_registry) &
    !is_excluded &
    !(is_blocked & !is_chemical)

seed_keys <- c(
    token_list$MANUFACTURER[is_seed],
    token_list$MANUFACTURER_PARENT[is_seed]
)
seed_keys <- unique(seed_keys[nzchar(seed_keys)])

shares_manufacturer <- seed_keys |>
    purrr::map(function(key) {
        flag_token_subset(token_list$MANUFACTURER, key) |
            flag_token_subset(token_list$MANUFACTURER_PARENT, key)
    }) |>
    purrr::reduce(`|`)

names_other_botanical <- c("SUB_PRODUCT_TYPE", "PRODUCT_DESCRIPTION") |>
    purrr::map(function(field) {
        flag_pattern(light_list[[field]], OTHER_BOTANICAL)
    }) |>
    purrr::reduce(`|`)

is_sibling <- !is_chemical &
    !is_registry &
    category_vec %in% SIBLING_SCOPE &
    shares_manufacturer &
    !names_other_botanical

has_evidence <- is_chemical | is_registry | is_sibling
is_candidate <- has_evidence & !is_excluded & !(is_blocked & !is_chemical)

evidence_class <- dplyr::case_when(
    !is_candidate ~ NA_character_,
    is_chemical ~ "chemical",
    is_registry ~ "registry",
    is_sibling ~ "sibling",
    .default = NA_character_
)

label_pattern_7oh <- rules_df |>
    dplyr::filter(rule_id %in% LABEL_RULES_7OH) |>
    dplyr::pull(pattern) |>
    paste(collapse = "|")

scheduled_compound_pattern <- rules_df |>
    dplyr::filter(rule_id %in% SCHEDULED_COMPOUND_RULES) |>
    dplyr::pull(pattern) |>
    paste(collapse = "|")

names_scheduled_compound <- TEXT_FIELDS |>
    purrr::map(function(field) {
        flag_pattern(light_list[[field]], scheduled_compound_pattern)
    }) |>
    purrr::reduce(`|`)

evidence_df <- rule_hits_df |>
    dplyr::filter(
        rule_id %in% rules_df$rule_id[rules_df$rule_type %in% EVIDENCE_TYPES]
    ) |>
    dplyr::summarize(
        matched_rule_ids = paste(sort(unique(rule_id)), collapse = "|"),
        matched_fields = paste(sort(unique(field)), collapse = "|"),
        .by = row_id
    )

registry_source_df <- registry_hits_df |>
    dplyr::summarize(
        registry_sources = paste(sort(unique(source_id)), collapse = "|"),
        registry_entities = paste(sort(unique(entity_key)), collapse = "|"),
        .by = row_id
    )

sibling_seed_df <- tibble::tibble(
    row_id = which(is_sibling),
    sibling_seed = token_list$MANUFACTURER[is_sibling]
)

hill_keys <- registry_entities_df |>
    dplyr::filter(source_id == SOURCE_HILL) |>
    dplyr::pull(entity_key)

is_hill_brand <- hill_keys |>
    purrr::map(function(key) {
        flag_token_subset(token_list$BRAND, key)
    }) |>
    purrr::reduce(`|`)

compound_brand_key <- recode_brand_key(
    master_df$BRAND[names_scheduled_compound & is_candidate]
) |>
    unique() |>
    setdiff("")

has_compound_brand <- recode_brand_key(master_df$BRAND) %in% compound_brand_key

## Brand-level flag: a brand in Hill et al's catalog, or a brand with any
## product naming 7-OH or pseudoindoxyl.
is_concentrated_7oh_brand <- (is_hill_brand | has_compound_brand) &
    is_candidate

classified_df <- master_df |>
    dplyr::transmute(
        row_id = dplyr::row_number(),
        gtin = GTIN,
        brand = BRAND,
        manufacturer = MANUFACTURER,
        product_description = PRODUCT_DESCRIPTION,
        product_type = PRODUCT_TYPE,
        sub_product_type = SUB_PRODUCT_TYPE,
        category = CATEGORY,
        subcategory = SUBCATEGORY,
        pdi_text_product_form = recode_form(
            paste(PRODUCT_TYPE, SUB_PRODUCT_TYPE, PRODUCT_DESCRIPTION)
        ),
        flavor_status = recode_flavor(FLAVOR),
        is_concentrated_7oh_label = flag_pattern(
            light_list$PRODUCT_DESCRIPTION,
            label_pattern_7oh
        ),
        is_7oh_or_pseudoindoxyl_label = flag_pattern(
            light_list$PRODUCT_DESCRIPTION,
            scheduled_compound_pattern
        ),
        is_concentrated_7oh_brand = is_concentrated_7oh_brand,
        evidence_class = evidence_class,
        is_candidate = is_candidate
    ) |>
    dplyr::left_join(evidence_df, by = "row_id") |>
    dplyr::left_join(registry_source_df, by = "row_id") |>
    dplyr::left_join(sibling_seed_df, by = "row_id")

## Assemble ----
out_df <- classified_df |>
    dplyr::filter(is_candidate) |>
    dplyr::select(
        gtin,
        brand,
        manufacturer,
        product_description,
        product_type,
        sub_product_type,
        category,
        subcategory,
        pdi_text_product_form,
        flavor_status,
        is_concentrated_7oh_label,
        is_7oh_or_pseudoindoxyl_label,
        is_concentrated_7oh_brand,
        evidence_class,
        matched_rule_ids,
        matched_fields,
        registry_sources,
        registry_entities,
        sibling_seed
    )

## Save ----
readr::write_csv(out_df, CANDIDATES_PATH)
