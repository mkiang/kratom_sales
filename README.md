## Kratom-Related Product Sales in Convenience Stores

<p align="center">
  <img src="./plots/fig1_timeseries.jpg" width="750px" />
</p>

This repository, [`kratom_sales`](https://github.com/mkiang/kratom_sales), contains reproducible code and aggregate data for our research letter, "[Kratom-Related Product Sales in Convenience Stores](https://doi.org/10.1001/jama.2026.24542)", in *JAMA*. We use SKU-level point-of-sale records from a panel of independent and small-chain US convenience stores ([PDI Technologies](https://pditechnologies.com/), accessed through a license with [Dewey Data](https://doi.org/10.82551/2EZQ-RR86)) to measure sales of kratom-related products, including 7-hydroxymitragynine (7-OH) products, from July 2016 through June 2026. We describe how many stores sold these products, the forms of products sold, trends in sales of these products, and how concentrated sales were across products.

The full citation is:

> Mann A, Elser H, Lembke A, Humphreys K, Kiang MV. Kratom-related product sales in convenience stores. *JAMA*. Published online December 16, 2026. doi:[10.1001/jama.2026.24542](https://doi.org/10.1001/jama.2026.24542)

## Issues

Please report issues via the [issues page](https://github.com/mkiang/kratom_sales/issues).

## About this repository

All code can be found in the `./code` folder and is designed to be run sequentially. The first few lines of each code file contain a brief description of the tasks related to that file.

### Overall structure

- **`./code`**: Contains all analytic code (see the **`./code` folder** section below). Code files are meant to be run sequentially. 
- **`./data`**: Contains processed, shareable, aggregate data files (CSV format) read by the figures and tables. See [`./data/README.md`](./data/README.md).
- **`./data_raw`**: Contains the publicly available sources used to identify kratom brands and manufacturers (a [state registry](https://agriculture.wv.gov/wp-content/uploads/Registered-Kratom-Products.pdf), a [published product catalog](https://doi.org/10.1016/j.drugalcdep.2025.112701), and [FDA warning letters](https://www.fda.gov/news-events/press-announcements/fda-issues-warning-letters-firms-marketing-products-containing-7-hydroxymitragynine)). See [`./data_raw/README.md`](./data_raw/README.md).
- **`./data_private`**: Contains the files derived from the licensed PDI data (our copy of the extract and panels has been deleted). These files are **not included in this repository**, except the pull digests and manifests and a verification-file template (see **Data availability** below). See [`./data_private/README.md`](./data_private/README.md).
- **`./output`**: Contains `fig1_timeseries.csv`, the monthly data plotted in panel A of the Figure. Panel B is drawn from `./data/concentration_by_year.csv` and the eFigure from `./data/sample_flow.csv`.
    - `month` (date): The month.
    - `rate` (decimal): Kratom-related units per reporting store-month.
    - `share` (decimal): The percent of kratom-related units that were 7-OH products.
    - `units_7oh_per_rsm` (decimal): 7-OH units per reporting store-month (`rate` x `share` / 100).
    - `fitted`, `fitted_lower`, `fitted_upper` (decimal): The fitted joinpoint line and its 95% CI.
- **`./plots`**: Contains all figures in PDF (vector) and JPG formats.
- **`./qmd`**: Contains Quarto documents for the Table, the claim-source table, and a sensitivity analysis.
- **`config.yml`**: Project-wide parameters (see the **`config.yml`** section below).

The analytic pipeline is designed to be agnostic to *how* one does the verification as long as the verification output is in the expected format. We used a combination of AI agents and manual web searches to verify barcodes and product information. Our verification process is in the `./verification` folder described below. Other researchers may decide to use other processes. 

- **`./verification`**: Contains the external verification workspace (saved copies of web pages, the review app, the record the reviewers graded, and their grades). Because this folder contains copyrighted material, it is **not included on GitHub** except for [`./verification/README.md`](./verification/README.md), which describes the workflow, and example AI prompts in [`./verification/prompts`](./verification/prompts). Researchers who receive data access from Dewey can request this folder, together with the two verification tables it reads. 

### `./code` folder

- **`01_extract_registries.R`**: Extracts kratom brand and manufacturer names from a [state registry](https://agriculture.wv.gov/wp-content/uploads/Registered-Kratom-Products.pdf), a [published product catalog](https://doi.org/10.1016/j.drugalcdep.2025.112701), [FDA warning letters](https://www.fda.gov/news-events/press-announcements/fda-issues-warning-letters-firms-marketing-products-containing-7-hydroxymitragynine), and a [published survey of vape shops](https://journals.newprairiepress.org/hbr/article/id/21124/).
    - *Note:* the vape-shop brands were transcribed by hand into the script.
- **`02_pull_reference_tables.R`**: Downloads the vendor's product catalog (Master GTIN) and store table (Stores Info) from Dewey Data.
    - *Note:* requires a Dewey Data subscription and your credentials in `secrets.R`. Files already downloaded are skipped.
- **`03_classify_skus.R`**: Finds every candidate kratom-related barcode in the vendor's product catalog, using chemical terms, the names from `01`, and other products from the same manufacturers, and writes them out for verification.
    - *Note:* the matching rules are written in the script.
- **`04_pull_transaction_aggregates.R`**: Downloads the daily store-by-barcode sales records (the Daily Aggregation table) from Dewey Data and aggregates each file to store-month totals (daily for candidate barcodes) and barcode-month totals.
    - *Note:* requires a Dewey Data subscription. The source files total about 820 GB (only the needed columns are read), and the files it writes total about 77 GB. Store-level sales are kept only for the barcodes in `candidate_gtins.csv` when `04` runs, so any change to the candidate list means pulling every file again. Per our data use agreement, our copy of all these data has been deleted — because the data may change over time, our numbers may not be exactly replicable. 

---

#### Between `04` and `05`: human verification required

**`05` needs a completed verification file.** Every candidate barcode that `03` writes to `./data_private/coding/candidate_gtins.csv` must be checked against external sources and recorded in the verification file named in `config.yml`. To skip this step, set `use: false` under `verification` in `config.yml`. Every candidate is then analyzed, and 7-OH content and product form come from the vendor's product text instead.

The verification file can be made by hand or with any tool. It has one row per barcode, and every column is read as text. A template with example rows is `./data_private/coding/verified_gtins_TEMPLATE.csv`; copy it to `verified_gtins.csv` and replace the rows.

- **`gtin`**: The barcode, padded to 14 digits (shorter values are zero-padded on read).
- **`contains_7oh`**: Whether the product is marketed as containing 7-OH as an active ingredient. Trace 7-OH listed in an alkaloid panel does not count.
    - *Options:* `TRUE` or `FALSE`.
- **`contains_pseudoindoxyl`**: The same standard for mitragynine pseudoindoxyl.
    - *Options:* `TRUE` or `FALSE`.
- **`product_form`**: The product's form.
    - *Options:* `capsule`, `tablet`, `powder`, `drink`, `liquid_shot`, or `unknown`.
- **`status`** (optional): Whether the barcode is analyzed. Only `verified` rows are analyzed.
    - *Default:* `verified`.
    - *Options:* `verified`, `not_kratom`, `single_source`, or `not_confirmed_on_review`.
- **`evidence_type`** (optional): The kind of evidence for 7-OH or mitragynine pseudoindoxyl content. The primary 7-OH definition counts `label_or_listing` only.
    - *Default:* `label_or_listing`.
    - *Options:* `label_or_listing` or `assay`.

A candidate missing from the file is excluded as having no public page showing its barcode.

Our verification file is `./data_private/coding/verified_gtins.csv`, and its evidence is `./data_private/coding/verified_gtin_sources.csv` (neither is public but both will come with the `./verification` folder on request to researchers who received data access from Dewey). A barcode is `verified` when at least two independent websites state that the product contains kratom, 7-OH, or mitragynine pseudoindoxyl and at least one page shows the identical barcode. Two reviewers checked every claim that rests on a web page against the saved copy of that page; see [`./verification/README.md`](./verification/README.md). The shareable version of this evidence is [`./data/claim_sources.csv`](./data/claim_sources.csv).

To reuse our verified barcodes instead, build the file from `./data/claim_sources.csv`, which has one row per claim and source, taking one row per `gtin`:

- **`status`**: The `status` column.
- **`contains_7oh`**, **`contains_pseudoindoxyl`**: The `claim_value` of the claim of the same name.
- **`product_form`**: The `claim_value` of the `form` claim.
- **`evidence_type`**: The non-blank `evidence_type` on the barcode's `contains_7oh` or `contains_pseudoindoxyl` rows, or `label_or_listing` if there is none.
    - *Note:* built this way, these columns match our own file for every barcode. A candidate from your own pull that is not in the table is excluded unless you verify it.

---

- **`05_apply_verification.R`**: Applies the verification file to the candidates and writes every candidate with its verification result, 7-OH flags, and form (`./data_private/coding/sku_classification.csv`) and a count by evidence class (`./data/classification_summary.csv`). 
    - *Note:* rows it drops or changes are listed in `./data_private/coding/verification_log.csv`.
- **`06_build_analytic_panel.R`**: Aggregates the transaction records into store-month, store-month-by-category, and barcode-month panels.
    - *Note:* takes about 4 minutes.
- **`07_calculate_sales.R`**: Calculates the monthly sales series, the annual Table, units by product form and flavor, the 7-OH share under each definition of a 7-OH product, and the same measures for every candidate barcode.
- **`08_fit_joinpoint.R`**: Fits the joinpoint model to monthly kratom-related units per reporting store-month and calculates 95% CIs for the fitted line, breakpoints, and slopes.
- **`09_calculate_concentration.R`**: Calculates each year's cumulative share of units by product rank.
- **`10_calculate_sample_flow.R`**: Counts units, stores, and barcodes at each step from the delivered data to the analytic sample, and summarizes the extract (records, catalog coverage, chain sizes).
- **`11_fig_timeseries.R`**: Generates the Figure.
    - *Note:* uses the `quartz` PDF device and the Arial Narrow font, which require macOS (as do `12` and `99`).
- **`12_figS1_sample_flow.R`**: Generates the eFigure (sample-flow diagram).
- **`13_calculate_claim_sources.R`**: Builds the claim-source table (`./data/claim_sources.csv`) from the verification record and the reviewers' grades.
    - *Note:* needs the verification workspace in `./verification`. The public file has no sales figures.
- **`99_figSX_product_form.R`**: Generates a product-form figure that is not in the manuscript.
- **`utils.R`**: Helper functions for the Dewey Data API, used by `02` and `04`.
- **`mk_nytimes.R`**: The ggplot2 theme for every figure.
- **`secrets_TEMPLATE.R`**: Template for `secrets.R`. Rename it to `secrets.R` and add your Dewey API key and endpoints.
    - `DEWEY_API_KEY`: your Dewey API key, created in the Dewey website under **Connections → Add Connection**.
    - `DEWEY_MASTER_GTIN`, `DEWEY_STORES_INFO`: the API endpoints of the PDI Master GTIN and Stores Info tables, used by `02`. Each table's endpoint is on its product page under **Get / Subscribe → Connect to API**.
    - `DEWEY_TRANSACTIONS`: the API endpoint of the PDI Daily Aggregation table, used by `04`.
    - `PRIVATE_TERMS`: the store and place names that `13` masks in `./data/claim_sources.csv` (not public).

### `config.yml`

- **`start_date`, `end_date`**: Set the analysis window. 
    - *Default:* `"2016-07-01"` and `"2026-06-30"`. 
    - *Options:* dates as `"YYYY-MM-DD"`. The data run from January 2016 to July 2026. 
    - *Note:* `start_date` must be the first of a month. Months before July 2016 are sparse and July 2026 is partial. The partial years (`SIX_MONTH_YEARS` in `07`), the 2016 and 2026 labels in the figures, and the period labels and comparisons in the `./qmd` documents are hard-coded.
- **`excluded_jurisdictions`**: Drops stores in these jurisdictions from store-month measures. Product counts and concentration are built from barcode-month totals, which keep them.
    - *Default:* `["PR"]`. 
    - *Options:* state codes, or `[]` to keep every store. 
- **`definition_7oh`**: Defines which products count as 7-OH products. 
    - *Default:* `"7oh_or_pseudoindoxyl"` (7-OH or mitragynine pseudoindoxyl). 
    - *Options:* `"7oh_or_pseudoindoxyl"` or `"7oh"` (7-OH only). 
- **`verification: use`**: Analyzes only verified barcodes (`true`) or every candidate barcode (`false`). 
    - *Default:* `true`. Re-run from `05` after a change.
- **`verification: file`**: The verification file `05` reads. 
    - *Default:* `"data_private/coding/verified_gtins.csv"`. *Options:* any path in the project. 
- **`claim_sources: min_units`, `min_stores`**: Units sold appear in `./data_private/coding/claim_sources_unredacted.csv` (not shared) only for barcodes that sold at least `min_units` units in at least `min_stores` stores. 
    - *Default:* `50` and `20`. 
    - *Options:* whole numbers. Re-run `13` after a change.
- **`r_seed`**: Random seed for the joinpoint fit. 
    - *Default:* `94304`. 
    - *Options:* any integer. Re-run from `08` after a change.
- **`memory_limit`**: Memory DuckDB uses before spilling to disk. 
    - *Default:* `"64GB"`. 
    - *Options:* a size such as `"8GB"` — about half the machine's memory.
- **`http_retries`, `http_timeout`**: Retries and seconds per request when `04` downloads data. 
    - *Default:* `5` and `180`. 
    - *Options:* whole numbers.

### `./qmd` folder

Each document can be rendered with `quarto render` from the project root (e.g., `quarto render qmd/table_growth_decomposition.qmd`).

- **`table_growth_decomposition.qmd`**: The Table — annual summary of kratom-related and 7-OH sales.
- **`claim_sources.qmd`**: A summary by claim and a table of every claim and source in `./data/claim_sources.csv`.
- **`sensitivity_all_candidates.qmd`**: The main measures recalculated for every candidate barcode, verified or not.

## Authors

- [Amy Mann](https://amysmann.com/)
- [Holly Elser](https://www.med.upenn.edu/neurology/elser-holly.html)
- [Anna Lembke](https://profiles.stanford.edu/anna-lembke)
- [Keith Humphreys](https://profiles.stanford.edu/keith-humphreys)
- [Mathew V Kiang](https://mathewkiang.com) (![Github](http://i.imgur.com/9I6NRUm.png): [mkiang](https://github.com/mkiang))

## Acknowledgements

We acknowledge the use of AI models for data extraction and coding assistance. Specifically, Anthropic's Opus 5.5 and Sonnet 5.5 were used to identify potential matches of barcodes with online retailers and extract relevant information from those webpages. In addition, Opus 5.5 was used for code linting, debugging, refactoring, and documentation (including this and other `README` files). In addition, we used Opus 5.5 to create a web application to assist with human verification of each website and to ensure the output was in the correct format. Otherwise, AI was not used for any content generation or editing prose. MVK takes full responsibility for this work.

**Conflict of Interest Disclosures:** AL has been retained as a paid medical expert witness in opioid and social media litigation, outside the submitted work. HE is an Associate Editor of *JAMA Neurology*. KH is a non-executive director of Indivior Inc., outside the submitted work. AM and MVK have no conflicts to disclose.

## Notes on reproducibility

### Data availability

The data used in this study were produced by [PDI Technologies](https://pditechnologies.com/) and accessed through [Dewey Data Inc.](https://www.deweydata.io) They are licensed, proprietary data and cannot be shared by the authors. To request access, contact Dewey at [deweydata.io](https://www.deweydata.io). Researchers who obtain access can reproduce and extend our analysis with the code in this repository.

In accordance with our data use agreement, `./data` contains only aggregated data, and no file has one row per store. The one data file that lists barcodes is `./data/claim_sources.csv`, which gives each verified barcode and the public web pages behind each claim about it. `./qmd/claim_sources.html` displays the same table and adds nothing to it. The sources in `./data_raw` are publicly available.

Scripts `03`, `05` through `07`, `09`, `10`, and `13` need the licensed data. Scripts `01`, `08`, `11`, `12`, and `99` and the documents in `./qmd` run from `./data` and `./data_raw` alone.

### Computational requirements

The licensed transaction extract is about 77 GB on disk, and the derived panels are about 2 GB. On a Mac with 128 GB of memory, the transaction download (`04`) took about 90 minutes, building the panels (`06`) takes about 4 minutes, and every other script takes a few seconds. DuckDB's memory limit is set in `config.yml`.

### Package management

This project uses the [`{tidyverse}`](https://www.tidyverse.org/) packages and:

- [`{arrow}`](https://arrow.apache.org/docs/r/), [`{duckdb}`](https://r.duckdb.org/), [`{DBI}`](https://dbi.r-dbi.org/), and [`{dbplyr}`](https://dbplyr.tidyverse.org/) to query the transaction data,
- [`{httr2}`](https://httr2.r-lib.org/) to download data from Dewey Data,
- [`{pdftools}`](https://cran.r-project.org/package=pdftools) and [`{rvest}`](https://rvest.tidyverse.org/) to read the external sources,
- [`{segmented}`](https://cran.r-project.org/package=segmented) to fit the joinpoint model,
- [`{patchwork}`](https://patchwork.data-imaginist.com/), [`{ggblend}`](https://mjskay.github.io/ggblend/), [`{ggsci}`](https://nanx.me/ggsci/), [`{ggtext}`](https://wilkelab.org/ggtext/), [`{glue}`](https://glue.tidyverse.org/), and [`{scales}`](https://scales.r-lib.org/) for figures,
- [`{knitr}`](https://yihui.org/knitr/) and [`{kableExtra}`](https://haozhu233.github.io/kableExtra/) for tables,
- [`{config}`](https://cran.r-project.org/package=config), [`{digest}`](https://cran.r-project.org/package=digest), [`{fs}`](https://cran.r-project.org/package=fs), and [`{here}`](https://here.r-lib.org/) for project management.

Run `renv::restore()` to get the correct package versions.

### Session info

```r
> sessioninfo::session_info()
─ Session info ───────────────────────────────────────────────────────────────
 setting  value
 version  R version 4.5.2 (2025-10-31)
 os       macOS 27.0.1
 system   aarch64, darwin20
 ui       X11
 language (EN)
 collate  en_US.UTF-8
 ctype    en_US.UTF-8
 tz       America/Los_Angeles
 date     2026-10-21
 pandoc   3.10.1 @ /opt/homebrew/bin/ (via rmarkdown)
 quarto   1.9.32 @ /usr/local/bin/quarto

─ Packages ───────────────────────────────────────────────────────────────────
 package      * version  date (UTC) lib source
 arrow        * 22.0.0.1 2025-12-23 [1] CRAN (R 4.5.2)
 askpass        1.2.1    2024-10-04 [1] CRAN (R 4.5.0)
 assertthat     0.2.1    2019-03-21 [1] CRAN (R 4.5.0)
 bit            4.6.0    2025-03-06 [1] CRAN (R 4.5.0)
 bit64          4.6.0-1  2025-01-16 [1] CRAN (R 4.5.0)
 chromote       0.5.1    2025-04-24 [1] CRAN (R 4.5.0)
 cli            3.6.6    2026-04-09 [1] CRAN (R 4.5.2)
 DBI          * 1.3.0    2026-02-25 [1] CRAN (R 4.5.2)
 dbplyr       * 2.5.1    2025-09-10 [1] CRAN (R 4.5.0)
 digest       * 0.6.39   2025-11-19 [1] CRAN (R 4.5.2)
 dplyr        * 1.2.0    2026-02-03 [1] CRAN (R 4.5.2)
 duckdb       * 1.4.4    2026-01-28 [1] CRAN (R 4.5.2)
 evaluate       1.0.5    2025-08-27 [1] CRAN (R 4.5.0)
 farver         2.1.2    2024-05-13 [1] CRAN (R 4.5.0)
 fastmap        1.2.0    2024-05-15 [1] CRAN (R 4.5.0)
 forcats      * 1.0.1    2025-09-25 [1] CRAN (R 4.5.0)
 fs           * 2.0.1    2026-03-24 [1] CRAN (R 4.5.2)
 generics       0.1.4    2025-05-09 [1] CRAN (R 4.5.0)
 ggblend      * 0.1.2    2025-10-05 [1] CRAN (R 4.5.0)
 ggplot2      * 4.0.3    2026-04-22 [1] CRAN (R 4.5.2)
 ggsci        * 4.2.0    2025-12-17 [1] CRAN (R 4.5.2)
 ggtext       * 0.1.2    2022-09-16 [1] CRAN (R 4.5.0)
 glue         * 1.8.1    2026-04-17 [1] CRAN (R 4.5.2)
 gridtext       0.1.5    2022-09-16 [1] CRAN (R 4.5.0)
 gtable         0.3.6    2024-10-25 [1] CRAN (R 4.5.0)
 here         * 1.0.2    2025-09-15 [1] CRAN (R 4.5.0)
 hms            1.1.4    2025-10-17 [1] CRAN (R 4.5.0)
 htmltools      0.5.9    2025-12-04 [1] CRAN (R 4.5.2)
 httr           1.4.8    2026-02-13 [1] CRAN (R 4.5.2)
 httr2        * 1.2.2    2025-12-08 [1] CRAN (R 4.5.2)
 jsonlite       2.0.0    2025-03-27 [1] CRAN (R 4.5.0)
 kableExtra   * 1.4.0    2024-01-24 [1] CRAN (R 4.5.0)
 knitr        * 1.51     2025-12-20 [1] CRAN (R 4.5.2)
 later          1.4.5    2026-01-08 [1] CRAN (R 4.5.2)
 lattice        0.22-9   2026-02-09 [1] CRAN (R 4.5.2)
 lifecycle      1.0.5    2026-01-08 [1] CRAN (R 4.5.2)
 lubridate    * 1.9.5    2026-02-04 [1] CRAN (R 4.5.2)
 magrittr       2.0.5    2026-04-04 [1] CRAN (R 4.5.2)
 MASS         * 7.3-65   2025-02-28 [1] CRAN (R 4.5.2)
 nlme         * 3.1-168  2025-03-31 [1] CRAN (R 4.5.2)
 otel           0.2.0    2025-08-29 [1] CRAN (R 4.5.0)
 patchwork    * 1.3.2    2025-08-25 [1] CRAN (R 4.5.0)
 pdftools     * 3.7.0    2026-01-30 [1] CRAN (R 4.5.2)
 pillar         1.11.1   2025-09-17 [1] CRAN (R 4.5.0)
 pkgconfig      2.0.3    2019-09-22 [1] CRAN (R 4.5.0)
 processx       3.8.6    2025-02-21 [1] CRAN (R 4.5.0)
 promises       1.5.0    2025-11-01 [1] CRAN (R 4.5.0)
 ps             1.9.1    2025-04-12 [1] CRAN (R 4.5.0)
 purrr        * 1.2.1    2026-01-09 [1] CRAN (R 4.5.2)
 qpdf           1.4.1    2025-07-02 [1] CRAN (R 4.5.0)
 R6             2.6.1    2025-02-15 [1] CRAN (R 4.5.0)
 rappdirs       0.3.4    2026-01-17 [1] CRAN (R 4.5.2)
 RColorBrewer   1.1-3    2022-04-03 [1] CRAN (R 4.5.0)
 Rcpp           1.1.2    2026-07-05 [1] CRAN (R 4.5.2)
 readr        * 2.1.6    2025-11-14 [1] CRAN (R 4.5.2)
 rlang          1.2.0    2026-04-06 [1] CRAN (R 4.5.2)
 rmarkdown      2.30     2025-09-28 [1] CRAN (R 4.5.0)
 rprojroot      2.1.1    2025-08-26 [1] CRAN (R 4.5.0)
 rstudioapi     0.18.0   2026-01-16 [1] CRAN (R 4.5.2)
 rvest        * 1.0.5    2025-08-29 [1] CRAN (R 4.5.0)
 S7             0.2.2    2026-04-22 [1] CRAN (R 4.5.2)
 scales       * 1.4.0    2025-04-24 [1] CRAN (R 4.5.0)
 segmented    * 2.2-1    2026-01-29 [1] CRAN (R 4.5.2)
 sessioninfo    1.2.3    2025-02-05 [1] CRAN (R 4.5.0)
 stringi        1.8.7    2025-03-27 [1] CRAN (R 4.5.0)
 stringr      * 1.6.0    2025-11-04 [1] CRAN (R 4.5.0)
 svglite        2.2.2    2025-10-21 [1] CRAN (R 4.5.0)
 systemfonts    1.3.1    2025-10-01 [1] CRAN (R 4.5.0)
 textshaping    1.0.4    2025-10-10 [1] CRAN (R 4.5.0)
 tibble       * 3.3.1    2026-01-11 [1] CRAN (R 4.5.2)
 tidyr        * 1.3.2    2025-12-19 [1] CRAN (R 4.5.2)
 tidyselect     1.2.1    2024-03-11 [1] CRAN (R 4.5.0)
 tidyverse    * 2.0.0    2023-02-22 [1] CRAN (R 4.5.0)
 timechange     0.4.0    2026-01-29 [1] CRAN (R 4.5.2)
 tzdb           0.5.0    2025-03-15 [1] CRAN (R 4.5.0)
 vctrs          0.7.3    2026-04-11 [1] CRAN (R 4.5.2)
 viridisLite    0.4.3    2026-02-04 [1] CRAN (R 4.5.2)
 websocket      1.4.4    2025-04-10 [1] CRAN (R 4.5.0)
 withr          3.0.2    2024-10-28 [1] CRAN (R 4.5.0)
 xfun           0.56     2026-01-18 [1] CRAN (R 4.5.2)
 xml2           1.5.2    2026-01-17 [1] CRAN (R 4.5.2)

 [1] /Library/Frameworks/R.framework/Versions/4.5-arm64/Resources/library
 * ── Packages attached to the search path.

──────────────────────────────────────────────────────────────────────────────
```
