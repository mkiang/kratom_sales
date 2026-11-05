## `data_private/`

Licensed data and the files derived from it, which cannot be shared. The data are SKU-level point-of-sale records from PDI Technologies, licensed through Dewey Data under a data use agreement that does not permit redistribution. Everything in this folder is excluded from the public repository except this README, the two pull digests, the two pull manifests in `manifests/`, and the verification-file template in `coding/`. Researchers without their own licensed copy will not have the rest; the root `README.md` lists which scripts run without it.

### `coding/` (not public, except the template)

- **`candidate_gtins.csv`**: Every candidate kratom-related barcode, with the evidence that selected it, its flavor, and the 7-OH flags and form read from the vendor's product text. Written by `03_classify_skus.R`.
- **`claim_sources_unredacted.csv`**: `../data/claim_sources.csv` before redaction. It adds each barcode's units sold in the study window (blank below the thresholds in `config.yml`) and keeps quote text that names a store or a place. Written by `13_calculate_claim_sources.R`.
- **`sku_classification.csv`**: The candidates with external verification applied: whether each is verified, why not, its 7-OH flags, and its form. Written by `05_apply_verification.R`.
- **`verification_log.csv`**: Rows of the verification file that `05_apply_verification.R` dropped or changed on reading it; empty when the file is clean.
- **`verified_gtin_sources.csv`**: The evidence for `verified_gtins.csv`, one row per barcode and source page, with the page's URL and dates, the saved copy's file name and SHA-256, what the page shows, and verbatim quotes. Made by the workflow in [`../verification/README.md`](../verification/README.md).
- **`verified_gtins_TEMPLATE.csv`** (public): A template for the verification file, with example rows. Copy it to `verified_gtins.csv` and replace the rows.
- **`verified_gtins.csv`**: Our verification file, one row per candidate barcode found on a public web page. Written by `../verification/merge_grades.R` after the double review and read by `05_apply_verification.R` from the path in `config.yml`. Its required columns are described in the root `README.md`.

`verified_gtins.csv` and `verified_gtin_sources.csv` hold barcodes, so they are not public. They are shared with the `../verification/` folder on request; the public form of this evidence is `../data/claim_sources.csv`.

### `derived/` (not public)

Panels built from the extract by `06_build_analytic_panel.R` and read by the later analysis scripts. Per our data use agreement, our copy of these panels has been deleted.

- **`panel_gtin_month_panelwide.parquet`**: One row per barcode and month across all stores, with whether the barcode is in the product catalog.
- **`panel_store_month_subcategory.parquet`**: The same as `panel_store_month.parquet`, also by the vendor's category and subcategory.
- **`panel_store_month.parquet`**: One row per store, month, scan type, product group, and combination of the two 7-OH flags (one per definition of a 7-OH product).

### `dewey_digest_reference.csv` and `dewey_digest_transactions.csv` (public)

One row per Dewey table, recording which version of each table the analysis used. Written by `02_pull_reference_tables.R` (reference tables) and `04_pull_transaction_aggregates.R` (Daily Aggregation). They hold no product, store, or sales data.

- `table_name` (character): The Dewey table.
- `n_files` (integer): The number of files delivered.
- `total_bytes` (integer): Their total size in bytes.
- `min_partition_key`, `max_partition_key` (date): The earliest and latest partition date Dewey assigned to the files.
- `retrieved_on` (date): The date we downloaded the table.

### `dewey_raw/` (not public)

The licensed extract as the two download scripts write it. In our copy, this was a link to a folder outside the project. Per our data use agreement, our copy has been deleted.

- **`dewey_raw/reference/<table>/*.snappy.parquet`**: The Master GTIN (product catalog) and Stores Info tables as delivered. Written by `02_pull_reference_tables.R`.
- **`dewey_raw/transaction_shards/*.snappy.parquet`**: The Daily Aggregation table, aggregated to one file per source file. Written by `04_pull_transaction_aggregates.R`.
    - *Note:* each file holds partial sums, because source files are grouped by date, so every total needs summing across files. Two grouping sets share each file and are told apart by `grouping_id`; summing without filtering on it counts every unit twice.

### `manifests/reference_manifest.csv` and `manifests/transactions_manifest.csv` (public)

One row per delivered file, for exact replication and for checking our work. Written by `02_pull_reference_tables.R` and `04_pull_transaction_aggregates.R`. Download links are dropped before writing, and neither file holds the API key or an endpoint.

- `table_name` (character): The Dewey table.
- `file_name` (character): The file's name as delivered.
- `file_size_bytes` (integer): The file's size in bytes.
- `partition_key` (date): The partition date Dewey assigned to the file.
- `modified_at` (character): When Dewey last modified the file, as an ISO 8601 timestamp in UTC.
- `expires_at` (character): When the file's download link expired, as an ISO 8601 timestamp in UTC.

### Compliance

The data are governed by the PDI / Dewey data use agreement. The agreement's terms, the access list, and any retention or destruction requirements are held by the principal investigator. Do not copy this folder into any shared or public location.
