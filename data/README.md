## `data/`

Processed, aggregate data files behind the figures, tables, and other numbers we report. Every file is written by a script in `code/` and is never edited by hand. In accordance with our data use agreement, no file has one row per store. The one data file that lists barcodes is `claim_sources.csv`, which carries no sales figures. `../qmd/claim_sources.html` displays the same table and adds nothing to it.

Conventions used throughout:

- The study window runs from July 2016 through June 2026, so 2016 (July-December) and 2026 (January-June) cover 6 months each.
- A store-month is one store in one month. Reporting store-months are store-months with at least one recorded sale of any kind (including fuel and lottery), whether or not kratom-related. Carrying store-months are the subset with at least one kratom-related sale.
- Units are items sold, as the vendor records them, and can be fractional.
- Store-month measures leave out stores outside the 50 states and the District of Columbia (the `excluded_jurisdictions` setting in `config.yml`). Totals built from product-month data, such as product counts and `concentration_by_year.csv`, keep them.
- 7-OH products are products whose label, listing, or marketing names 7-OH or mitragynine pseudoindoxyl as an active ingredient (the `definition_7oh` setting in `config.yml`).
- Percentages run from 0 to 100.
- Missing values are written as `NA`, except in `claim_sources.csv`, where they are blank.

### `7oh_definition_sensitivity.csv`

The 7-OH share of kratom-related units under five definitions of a 7-OH product, by month, calendar year, and January to June of 2017 through 2026. One row per definition and period. Written by `07_calculate_sales.R`.

- `definition` (character): Which products count as 7-OH.
    - `7oh_or_pseudoindoxyl`: the product contains 7-OH or mitragynine pseudoindoxyl by label or listing evidence (the main analysis).
    - `7oh`: the product contains 7-OH by label or listing evidence.
    - `7oh_named_in_description`: the vendor's product description names 7-OH.
    - `7oh_or_pseudoindoxyl_named_in_description`: the vendor's product description names either compound.
    - `brand_level`: the brand is in the Hill et al catalog (`hill_2025` in `kratom_registries.csv`), or any of the brand's products names either compound.
- `period_type` (character): `month`, `year`, or `january_to_june`.
- `period` (character): `YYYY-MM` for months, `YYYY` otherwise.
- `units_7oh` (decimal): Units of 7-OH products under the definition.
- `units_kratom` (decimal): Kratom-related units.
- `n_products_7oh` (integer): Distinct 7-OH products sold under the definition.
- `perc_7oh_kratom_units` (decimal): `units_7oh` as a percent of `units_kratom`.

### `all_candidates_7oh_timing.csv`

The timing of the monthly 7-OH share, one row per universe. Written by `07_calculate_sales.R` and read by `qmd/sensitivity_all_candidates.qmd`.

- `universe` (character): `validated` or `all_candidates`, as in `all_candidates_sensitivity.csv`.
- `first_7oh_month` (character): First month with 7-OH sales (YYYY-MM).
- `peak_7oh_month` (character): Month with the highest 7-OH share of kratom-related units (YYYY-MM).
- `peak_perc_7oh_kratom_units` (decimal): The 7-OH share in that month.
- `last_month` (character): Last month of the study window (YYYY-MM).
- `last_perc_7oh_kratom_units` (decimal): The 7-OH share in that month.

### `all_candidates_sensitivity.csv`

The main measures for verified barcodes and for every candidate barcode, by calendar year and by January to June of 2017 through 2026. One row per universe and period. Periods in which exactly one unverified barcode sold are omitted. Written by `07_calculate_sales.R` and read by `qmd/sensitivity_all_candidates.qmd`.

- `universe` (character): `validated` (verified barcodes, the main analysis) or `all_candidates` (every candidate barcode, verified or not).
- `period_type` (character): `year` or `january_to_june`.
- `period` (integer): The calendar year.
- `kratom_units` (decimal): Kratom-related units sold.
- `units_7oh` (decimal): Units of 7-OH products.
- `reporting_store_months` (integer): Reporting store-months.
- `carrying_store_months` (integer): Carrying store-months.
- `n_products` (integer): Distinct products sold. `NA` on `january_to_june` rows.
- `rate` (decimal): Kratom-related units per reporting store-month.
- `selling_per_100` (decimal): Percent of reporting store-months that were carrying (accessibility).
- `units_where_sold` (decimal): Kratom-related units per carrying store-month (intensity).
- `perc_7oh_kratom_units` (decimal): 7-OH units as a percent of kratom-related units.

### `claim_sources.csv`

Every claim the verification record makes about each verified barcode, and the one barcode found not to be kratom-related, one row per barcode, claim, and source page. A barcode's `gtin`, `name`, and `status` repeat on each of its rows. Rows with `rule` `settled_by_code` or `changed_on_review` have no source. Written by `13_calculate_claim_sources.R` and read by `qmd/claim_sources.qmd`.

- `gtin` (character): The barcode, 14 digits.
- `name` (character): The product as identified on public pages.
- `status` (character): `verified`, or `not_kratom` for the one barcode found not to be kratom-related.
- `claim` (character): What is claimed.
    - `identifies_product`: the barcode is this product.
    - `kratom_related`: the product contains kratom, 7-OH, or mitragynine pseudoindoxyl.
    - `contains_7oh`: the product contains 7-OH.
    - `contains_pseudoindoxyl`: the product contains mitragynine pseudoindoxyl.
    - `form`: the product's form.
- `claim_value` (character): The value the verification record states: `TRUE` or `FALSE`, or the form (`capsule`, `drink`, `liquid_shot`, `powder`, or `tablet`).
- `evidence_type` (character): On a `TRUE` 7-OH or pseudoindoxyl claim, `label_or_listing` or `assay`. The analysis's 7-OH group counts `label_or_listing` evidence only.
- `rule` (character): What confirms the claim.
    - `one_page`: one supporting page.
    - `two_sites`: pages on two independent sites.
    - `every_row`: a recorded "no" where pages mention the compound; every mention was judged not to market the product as containing it.
    - `settled_by_code`: no saved page mentions the compound.
    - `changed_on_review`: reviewers corrected the value.
- `claim_human_verified` (integer): Number of reviewers (1 or 2) whose page checks met the rule. Blank if none.
- `source_url` (character): The page we cited, often a Wayback Machine copy or a store's product data endpoint.
- `accessed_date` (date): When we saved the page (YYYY-MM-DD).
- `local_source` (character): The saved copy's file name in `verification/cached_webpages/` (not shared publicly).
- `quote` (character): The page text behind the claim. On an `every_row` row it is the mention judged not to count. Blank when the mention appears only in the page markup. `[removed for privacy]` where the text names a store or a place.
- `product_quote` (character): On an `identifies_product` row, the page text naming the product. Blank when none was recorded, as on product data endpoints that give only the barcode. `[removed for privacy]` where the text names a store or a place.
- `human_verified` (integer): Number of reviewers (1 or 2) who confirmed this page for this claim. Blank if none. A reviewer marks pages until the claim's rule is met, so supporting pages a reviewer did not need are blank. Pages a reviewer rejected are omitted, as are pages read as not supporting the claim that no reviewer confirmed.

### `classification_summary.csv`

Candidate kratom-related barcodes by the evidence that made them candidates, and how many of each were verified by external sources, one row per evidence class. The shareable summary of the private per-barcode classification. Written by `05_apply_verification.R`.

- `evidence_class` (character): A barcode takes the first class that applies.
    - `chemical`: the product record names a kratom chemical or plant term (for example, kratom, mitragynine, or 7-OH).
    - `registry`: the brand or manufacturer appears in `kratom_registries.csv`.
    - `sibling`: the product shares a manufacturer with a `chemical` or `registry` candidate.
- `n_barcodes` (integer): Candidate barcodes in the class, including any with no sales in the study window (which `sample_flow.csv` does not count).
- `n_validated` (integer): Of those, barcodes verified by external sources (see `claim_sources.csv`).

### `concentration_by_year.csv`

Each year's kratom-related products ranked by units sold, one row per year and product. Written by `09_calculate_concentration.R` and read by `11_fig_timeseries.R` (Figure, panel B).

- `calendar_year` (integer): 2016 to 2026.
- `product_rank` (integer): The product's rank by units sold that year, 1 being the most.
- `product_share` (decimal): `product_rank` as a percent of that year's products, that is, the percent of products ranked at or above this one.
- `units` (decimal): The product's units sold that year.
- `share` (decimal): The product's percent of that year's kratom-related units.
- `cumulative_share` (decimal): The percent of that year's kratom-related units from products ranked at or above this one.

### `estimands_long.csv`

Three monthly series in long form, one row per measure and month. Written by `07_calculate_sales.R` and read by `08_fit_joinpoint.R`, `11_fig_timeseries.R` (Figure, panel A), and `qmd/table_growth_decomposition.qmd`.

- `measure` (character): The series.
    - `kratom_units_per_rsm`: kratom-related units per reporting store-month.
    - `kratom_carrying_per100rsm`: carrying store-months per 100 reporting store-months.
    - `7oh_perc_kratom_units`: 7-OH units as a percent of kratom-related units.
- `stratum` (character): Always `month`.
- `stratum_value` (date): The month, as its first day (YYYY-MM-DD).
- `variant` (character): Always `primary`.
- `numerator` (decimal): Kratom-related units, carrying store-months, or 7-OH units, matching `measure`.
- `denominator` (decimal): Reporting store-months for the first two measures, kratom-related units for the third.
- `estimate` (decimal): `numerator / denominator`, multiplied by 100 for `kratom_carrying_per100rsm` and `7oh_perc_kratom_units`.

### `extract_summary.csv`

A single row of counts describing the delivered extract, reported in the eMethods. Written by `10_calculate_sample_flow.R`.

- `source_records` (integer): Records in the delivered point-of-sale extract, each one store, day, and barcode or other sales key (such as a fuel or department key).
- `master_gtins` (integer): Products in the vendor's Master GTIN table.
- `master_units` (decimal): Barcode-scanned units within the study window on products the Master GTIN table describes.
- `stores_with_record` (integer): Stores in the study window with a record in the vendor's Stores Info table.
- `n_states` (integer): States with at least one of those stores, not counting the District of Columbia or Puerto Rico.
- `perc_stores_single_store` (decimal): Percent of stores in the study window that are a single-store business (chain size 1).
- `perc_stores_small_chain` (decimal): Percent of stores in the study window in chains of 10 or fewer stores.
- `max_chain_size` (integer): The largest chain size among those stores.

### `growth_by_year.csv`

Annual kratom-related sales, one row per calendar year. The data behind the Table. Written by `07_calculate_sales.R` and read by `qmd/table_growth_decomposition.qmd`.

- `calendar_year` (integer): 2016 to 2026.
- `kratom_units` (decimal): Kratom-related units sold.
- `reporting_store_months` (integer): Reporting store-months.
- `carrying_store_months` (integer): Carrying store-months.
- `units_7oh` (decimal): Units of 7-OH products.
- `rate` (decimal): Kratom-related units per reporting store-month.
- `selling_per_100` (decimal): Percent of reporting store-months that were carrying (accessibility).
- `units_where_sold` (decimal): Kratom-related units per carrying store-month (intensity). `rate` equals `selling_per_100 / 100` multiplied by `units_where_sold`.
- `perc_7oh_kratom_units` (decimal): 7-OH units as a percent of kratom-related units.
- `is_partial_year` (logical): `TRUE` for the 6-month years, 2016 and 2026.
- `n_products` (integer): Distinct kratom-related products (barcodes) sold.

### `joinpoint_band.csv`

The fitted joinpoint line for monthly kratom-related units per reporting store-month, with its 95% CI, one row per month. Written by `08_fit_joinpoint.R` and read by `11_fig_timeseries.R` (Figure, panel A).

- `month_key` (date): The month, as its first day (YYYY-MM-DD).
- `month_index` (integer): Months since July 2016 (0 to 119).
- `fitted` (decimal): Fitted kratom-related units per reporting store-month.
- `fitted_lower` (decimal): Lower bound of the 95% CI.
- `fitted_upper` (decimal): Upper bound of the 95% CI.

### `joinpoint_intervals.csv`

Breakpoints, segment slopes, and the average monthly percent change from the selected joinpoint model, one row per term. Written by `08_fit_joinpoint.R` and read by `11_fig_timeseries.R`.

- `term` (character): The quantity.
    - `breakpoint_1` to `breakpoint_3`: the months where the trend changes.
    - `slope_segment_1` to `slope_segment_4`: the trend within each segment.
    - `ampc_rising`: the average monthly percent change from July 2016 to the final breakpoint, weighting each segment by its number of months.
- `estimate` (decimal): For breakpoints, the location on the `month_index` scale. For slopes and `ampc_rising`, the monthly change in the natural log of kratom-related units per reporting store-month.
- `estimate_lower` (decimal): Lower bound of the 95% CI.
- `estimate_upper` (decimal): Upper bound of the 95% CI.
- `estimate_month` (date): For breakpoints, `estimate` as a month (rounded to the nearest month). `NA` for other terms.
- `lower_month` (date): For breakpoints, `estimate_lower` as a month. `NA` for other terms.
- `upper_month` (date): For breakpoints, `estimate_upper` as a month. `NA` for other terms.
- `mpc` (decimal): For slopes and `ampc_rising`, the monthly percent change, `100 * (exp(estimate) - 1)`. `NA` for breakpoints.
- `mpc_lower` (decimal): Lower bound of the 95% CI of `mpc`.
- `mpc_upper` (decimal): Upper bound of the 95% CI of `mpc`.
- `n_breakpoints` (integer): The number of breakpoints in the selected model.

### `joinpoint_selection.csv`

Model selection for the joinpoint regression, one row per number of breakpoints tried. Written by `08_fit_joinpoint.R`.

- `n_breakpoints` (integer): Number of breakpoints, 0 to 4.
- `bic` (decimal): Bayesian information criterion of the model. `NA` if the model failed to fit.
- `selected` (logical): `TRUE` for the model with the lowest BIC.

### `kratom_registries.csv`

Kratom brands and manufacturers named by four external sources, one row per entity name, entity type, and source. Written by `01_extract_registries.R` and read by `03_classify_skus.R`, which matches product records against it.

- `entity_name` (character): The brand or manufacturer name as the source gives it, folded to ASCII.
- `entity_type` (character): `brand` or `manufacturer`. For `fda_2025_06`, `manufacturer` is the firm the warning letter is addressed to (not necessarily the maker), and `brand` is a name that firm does business as.
- `source_id` (character): The source.
    - `wv_2026_08`: West Virginia Department of Agriculture, *Registered Kratom Products*, version 08/03/2026. 416 registered products naming 35 brands and 31 manufacturers. https://agriculture.wv.gov/wp-content/uploads/Registered-Kratom-Products.pdf. Accessed 2026-08-04; parsed from `data_raw/`.
    - `hill_2025`: Hill K, Boyer EW, Grundmann O, Smith KE. De facto opioids: Characterization of novel 7-hydroxymitragynine and mitragynine pseudoindoxyl product marketing. *Drug Alcohol Depend*. 2025;272:112701. doi:10.1016/j.drugalcdep.2025.112701. PMID 40373645. 304 online products, September 2024 to February 2025. Accessed 2026-08-04; parsed from `data_raw/`.
    - `fda_2025_06`: US Food and Drug Administration, warning letters to seven firms marketing 7-hydroxymitragynine products, all dated 2025-06-25. The 2025-07-15 date in circulation is the press announcement, not the letters. Accessed 2026-08-04; parsed from `data_raw/`.
    - `loparco_2026`: LoParco CR, Tillett KK, Berg CJ, Rossheim ME. Kratom brands in vape shops across the US. *Health Behavior Research*. 2026;9(1):Article 10. PMID 42445841. Table 1, the 26 brands named by at least 5 of 153 retailers, November to December 2023. Accessed 2026-08-04; transcribed by hand into `01_extract_registries.R` (the article is not redistributed here).

### `product_flavor_summary.csv`

Kratom-related units over the whole study window by product form and flavor status, one row per form and status. Flavor status is read from the vendor's flavor field. Written by `07_calculate_sales.R`.

- `product_form` (character): `capsule`, `drink`, `liquid_shot`, `powder`, or `tablet`. `unknown` marks a product whose form is not recorded and does not occur in these data.
- `flavor_status` (character): What the vendor's flavor field says.
    - `not_stated`: blank or "TBD".
    - `unflavored`: unflavored, original, natural, or classic.
    - `product_line`: a product-line name rather than a flavor (gold, black, black liquid, blue, green, feel free, or heat).
    - `named_flavor`: any other value.
- `n_products` (integer): Distinct products in the cell.
- `units` (decimal): Units in the cell.
- `perc_form_units` (decimal): The cell's percent of the form's units.
- `perc_kratom_units` (decimal): The cell's percent of all kratom-related units.

### `product_form_by_year.csv`

Kratom-related sales by product form and calendar year, one row per form and year. Form comes from the verified product identity. Written by `07_calculate_sales.R` and read by `99_figSX_product_form.R`.

- `calendar_year` (integer): 2016 to 2026.
- `product_form` (character): `capsule`, `drink`, `liquid_shot`, `powder`, or `tablet`. `unknown` marks a product whose form is not recorded and does not occur in these data.
- `n_products` (integer): Distinct products of the form sold that year.
- `units` (decimal): Units of the form.
- `units_7oh` (decimal): Units of 7-OH products of the form.
- `reporting_store_months` (integer): All reporting store-months that year, the same for every form.
- `units_per_rsm` (decimal): Units of the form per reporting store-month.
- `perc_kratom_units` (decimal): The form's percent of that year's kratom-related units.
- `perc_7oh_form_units` (decimal): 7-OH units as a percent of the form's units. `NA` when the form sold nothing that year.
- `is_partial_year` (logical): `TRUE` for the 6-month years, 2016 and 2026.

### `product_form_summary.csv`

Kratom-related products and units over the whole study window, one row per product form. Written by `07_calculate_sales.R`.

- `product_form` (character): `capsule`, `drink`, `liquid_shot`, `powder`, or `tablet`. `unknown` marks a product whose form is not recorded and does not occur in these data.
- `n_products` (integer): Distinct products of the form sold.
- `n_products_7oh` (integer): Of those, 7-OH products.
- `units` (decimal): Units of the form.
- `units_7oh` (decimal): Units of 7-OH products of the form.
- `perc_kratom_units` (decimal): The form's percent of all kratom-related units.
- `perc_7oh_units` (decimal): The form's percent of all 7-OH units.

### `sample_flow.csv`

The flow from every delivered point-of-sale record to the analytic sample of kratom-related sales, one row per box. The data behind the eFigure. Written by `10_calculate_sample_flow.R` and read by `12_figS1_sample_flow.R`, `qmd/table_growth_decomposition.qmd`, and `qmd/sensitivity_all_candidates.qmd`.

- `step` (integer): Position in the flow, 1 to 12.
- `kind` (character): The type of box.
    - `stage`: a box in the main column.
    - `exclusion_total`: everything removed at a step.
    - `exclusion_reason`: one reason within that total.
    - `split`: the final sample divided into 7-OH products and all other kratom-related products.
- `label` (character): The box's text.
- `units` (decimal): Units at the stage, or units removed. `NA` for exclusion reasons counted only in barcodes.
- `parent_units` (decimal): Units of the stage that this row's percent is taken from. `NA` where no percent is shown.
- `months` (integer): Months covered. `NA` where not shown.
- `stores` (integer): Stores. `NA` where not shown.
- `store_months` (integer): Store-months. `NA` where not shown.
- `barcodes` (integer): Distinct barcodes. `NA` where not shown.
