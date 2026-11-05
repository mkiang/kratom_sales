## `data_raw/`

Publicly available sources used to identify kratom brands and manufacturers, saved as downloaded. Scripts read from this folder and never write to it. Every source file here (all but `registry_snapshots/SNAPSHOT_MANIFEST.csv`) is read by `01_extract_registries.R`, which writes `../data/kratom_registries.csv`. Each source's full citation is in [`../data/README.md`](../data/README.md), under `kratom_registries.csv`. Two of these sources are revised in place at their URLs, so each saved copy is pinned by its SHA-256 in `registry_snapshots/SNAPSHOT_MANIFEST.csv`.

The fourth source, a published survey of vape shops (LoParco et al. 2026), is transcribed by hand into `01_extract_registries.R` and is not stored here.

### `registry_snapshots/fda_warning_letters/`

Seven US Food and Drug Administration warning letters to firms marketing 7-OH products, all dated 2025-06-25, saved as HTML on 2026-08-04. The FDA [announced the letters](https://www.fda.gov/news-events/press-announcements/fda-issues-warning-letters-firms-marketing-products-containing-7-hydroxymitragynine) on 2025-07-15. `01` reads each letter's page title for the firm's name and the names it does business as.

- [`7tabz-retail-llc-709546-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/7tabz-retail-llc-709546-06252025)
- [`hydroxie-llc-709661-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/hydroxie-llc-709661-06252025)
- [`my-smoke-wholesale-710314-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/my-smoke-wholesale-710314-06252025)
- [`relax-relief-rejuvenate-trading-llc-dba-rrr-trading-or-edp-kratom-709475-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/relax-relief-rejuvenate-trading-llc-dba-rrr-trading-or-edp-kratom-709475-06252025)
- [`royal-diamond-imports-inc-709540-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/royal-diamond-imports-inc-709540-06252025)
- [`shaman-botanicals-llc-709622-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/shaman-botanicals-llc-709622-06252025)
- [`thang-botanicals-inc-dba-7ohmz-7-ohmz-or-7ohmz-710190-06252025.html`](https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/thang-botanicals-inc-dba-7ohmz-7-ohmz-or-7ohmz-710190-06252025)

### `registry_snapshots/hill_2025_product_catalog.csv`

The product database from [Hill et al. (2025)](https://doi.org/10.1016/j.drugalcdep.2025.112701), with 304 7-OH and mitragynine pseudoindoxyl products sold online from September 2024 to February 2025. Exported on 2026-08-04 from the authors' [Google Sheet](https://docs.google.com/spreadsheets/d/1aHhGs1cCJ8_PENTNqhm1NI1wwaK99hUVG9CDRwKE69g/edit), which the article's supplement links to. `01` reads the `Brand Name` column.

### `registry_snapshots/SNAPSHOT_MANIFEST.csv`

One row per file in `registry_snapshots/`, recording where and when it was downloaded, its size, and its SHA-256. No script reads it; it identifies the exact copies used here. Because the files above are not versioned, their live links may differ from our archived copies. 

- `file` (character): The file's path, relative to `data_raw/`.
- `source` (character): The publisher and document.
- `source_version` (character): The version or date the source gives.
- `source_url` (character): Where the file was downloaded.
- `retrieved_on` (date): The download date.
- `bytes` (integer): The file's size.
- `sha256` (character): The file's SHA-256 hash.

### `registry_snapshots/wv_registered_kratom_products.pdf`

The West Virginia Department of Agriculture's list of registered kratom products, version 08/03/2026, with 416 products naming 35 brands and 31 manufacturers. Downloaded on 2026-08-04 from https://agriculture.wv.gov/wp-content/uploads/Registered-Kratom-Products.pdf. `01` reads each product's brand and manufacturer.
