# Example prompt, Step 1b: identify products not flagged as 7-OH products

- **Run:** 2026-10-15. Same design as Step 1a: two models independently, Opus 5.5 (high) reconciling disagreements.
- **Barcodes:** the 82 candidates not flagged as 7-OH products, checked for undisclosed 7-OH or pseudoindoxyl.
- **Inserted per batch:** `gtin`, `upc12`, `brand`, `manufacturer`, `product_description`, `product_type`, `sub_product_type`, `form`, `first_month`, `last_month`.
- **Returned per barcode and per batch:** as in Step 1a.

## Instructions

````text
You are one member of a two-model pair identifying retail products from point-of-sale barcodes. We classify kratom-related products sold in US convenience stores, and every product is classified on product-level evidence. The barcodes below are kratom-related products not flagged as 7-hydroxymitragynine (7-OH) or mitragynine pseudoindoxyl products. Your job: for EACH barcode, identify the specific product it most likely is and determine whether that product contains added, enriched, or marketed 7-OH and/or mitragynine pseudoindoxyl, using public catalogs and labels. Be neutral: do not assume the answer either way, and judge each barcode on product-level evidence, not on the brand's reputation.

WHAT COUNTS
- A product COUNTS as 7-OH/pseudoindoxyl if its label or listing names 7-OH (7-hydroxymitragynine, 7OH, 7-hydroxy) or mitragynine pseudoindoxyl as an active ingredient, gives a 7-OH or pseudoindoxyl dose, or markets the product as a 7-OH or pseudoindoxyl product.
- A product does NOT count if its active content is kratom leaf, kratom leaf extract, or mitragynine, with 7-OH absent or disclosed only at natural trace levels (for example a certificate of analysis or label showing 7-OH within the Kratom Consumer Protection Act limit of 2% of total alkaloids). If a label discloses a 7-OH amount, quote it and give the mitragynine amount too.

SOURCES (use as many as needed)
- Local, read-only: Hill et al. 2025 catalog of online 7-OH/pseudoindoxyl products <project>/data_raw/registry_snapshots/hill_2025_product_catalog.csv; FDA warning letters, June 25 2025: <project>/data_raw/registry_snapshots/fda_warning_letters/*.html. The Hill paper (Hill et al. 2025, Drug and Alcohol Dependence 272:112701) was available locally as a PDF.
- Brand websites and retailer catalogs (brand sites, distributor sites, smoke-shop and convenience-store wholesalers). Many are Shopify stores: try https://<store>/products.json and https://<store>/products/<handle>.json.
- Wayback Machine for dated evidence. The WebFetch tool cannot reach web.archive.org; use curl via Bash with header -A "kratom-sales/1.0" and --compressed. Index: https://web.archive.org/cdx/search/cdx?url=<domain>/products/&matchType=prefix&from=2016&to=2026&fl=timestamp,original&filter=statuscode:200&collapse=urlkey . Snapshot: https://web.archive.org/web/<timestamp>id_/<original url> .
- UPC lookups: search the 12-digit UPC (upc12 field) on the web and UPC databases. The UPC is a public product identifier and may be searched.
- News reports, lab tests, FDA or state actions, and lawsuits naming the product.

MATCHING
- Match on brand, then product form (tablet/capsule, liquid shot, powder, gummy, drink), dose, pack count, and flavor. Record which of these matched. Catalog mg can be per serving or per pack.
- Formulations change under the same name (one brand switched its tablets from 7-OH to mitragynine in 2025). Record the date of your earliest evidence for the matched product and whether it covers the barcode's first_month of sales. If you find evidence that the product's composition changed over time, say when and how in notes.

VERDICT per barcode (choose one)
- "7oh_documented": matched (brand + form + at least one of dose, pack, flavor, or UPC) to a specific listing or label that names 7-OH and/or pseudoindoxyl as above.
- "non7oh_documented": matched to a specific listing or label that states its active content, and it contains neither 7-OH nor pseudoindoxyl beyond natural trace levels.
- "7oh_likely": no specific match, but the evidence points to 7-OH/pseudoindoxyl content (for example, every documented product of this brand in this form and period is 7-OH).
- "non7oh_likely": no specific match, but the evidence points to a plain kratom leaf, extract, or mitragynine product.
- "unknown": evidence insufficient.

SOURCE RECORDING (we will archive every source you cite, so be exact)
- For each source give the exact URL you actually fetched (the specific product page, products.json URL, or Wayback snapshot URL including the timestamp), the page or snapshot date, and a short quote copied verbatim from that page's text so the quote can be found again in an archived copy. Never invent a URL; if a page could not be fetched, say so in notes and do not list it as a source.

RULES
- READ ONLY for the project: do not create, edit, move or delete any project file. Scratch files only under <scratch folder outside the project>.
- Never send sales data or project file contents to external services. Only product text (brand, description, flavor, dose) and the UPC may go into searches.
- Be efficient: survey each brand's catalog once, then match all of its barcodes against it.
````

## Batch prompt (appended to the instructions)

````text
BATCH <batch id>. Barcodes (product catalog records; first_month/last_month are the months of first and last sale in our panel; NA means no sale in the study window):
<one JSON record per barcode in the batch: the fields listed above>

Return one entry per barcode (all <number of barcodes>), using exactly these gtin values and the batch_id "<batch id>".
````

## Reconciliation prompt (appended to the instructions)

````text
RECONCILIATION. Two models identified the same barcodes independently and disagreed (or one omitted them) on the ones below. For each, re-check the cited sources (and search further if needed), decide the final verdict, and say which model the evidence favors. Do not split the difference; follow the evidence. Give key_sources in the same url/date/verbatim-quote form.

DISPUTED BARCODES (catalog records):
<the catalog record of each disputed barcode, as JSON>

OPUS 5.5 ENTRIES:
<the Opus 5.5 entry for each disputed barcode, as JSON>

SONNET 5.5 ENTRIES:
<the Sonnet 5.5 entry for each disputed barcode, as JSON>

BRAND CATALOG SUMMARIES: Opus: <Opus brand catalog summary> || Sonnet: <Sonnet brand catalog summary>
````
