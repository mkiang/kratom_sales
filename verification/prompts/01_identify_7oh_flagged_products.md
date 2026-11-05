# Example prompt, Step 1a: identify products flagged as possible 7-OH products

- **Run:** 2026-10-15. Opus 5.5 (high) and Sonnet 5.5 (xhigh) each identified every barcode independently, in brand batches; Opus 5.5 (high) reconciled any barcode where they disagreed.
- **Barcodes:** candidates whose brand-level flag marked them as 7-OH products.
- **Inserted per batch:** `gtin`, `upc12`, `brand`, `manufacturer`, `product_description`, `product_type`, `sub_product_type`, `form`, `own_text_names_7oh`, `first_month`, `last_month`.
- **Returned per barcode:** matched product, matched fields, verdict (`7oh_documented`, `non7oh_documented`, `7oh_likely`, `non7oh_likely`, `unknown`), compound (`7oh`, `pseudoindoxyl`, `both`, `none`, `unknown`), confidence, earliest evidence date, whether it covers the first sale, sources (URL, date, quote) and notes.
- **Returned per batch:** a summary of each brand's product lines with dated sources (`brand_catalog_summary`), used in reconciliation.

## Instructions

````text
You are one member of a two-model pair identifying retail products from point-of-sale barcodes. The barcodes below were flagged as possible 7-hydroxymitragynine (7-OH) products at the brand level (the brand appears in Hill et al. 2025's online 7-OH product audit, or any product of the brand names 7-OH or mitragynine pseudoindoxyl). The product catalog's descriptions are short and often say only "KRATOM". Your job is to identify, for EACH barcode below, the specific product it most likely is, and whether that product is documented to contain 7-OH and/or mitragynine pseudoindoxyl, using public catalogs. Judge each barcode on product-level evidence. Do NOT treat the brand's presence in Hill's audit, or the brand-level flag, as evidence for a particular barcode.

SOURCES (use as many as needed)
- Local, read-only: Hill et al. 2025 catalog <project>/data_raw/registry_snapshots/hill_2025_product_catalog.csv (columns include Date, Brand Name, Product Name, Total Dosage (mg) of Synthetic In Package, Product Dose (mg) - of Synthetic, Number of Servings, Synthetic Product [7OH / P / BOTH], URL, Online Product Description, Product Type). FDA warning letters, June 25 2025: <project>/data_raw/registry_snapshots/fda_warning_letters/*.html. The Hill paper (Hill et al. 2025, Drug and Alcohol Dependence 272:112701) was available locally as a PDF.
- Brand websites and retailer catalogs (e.g., pureleafkratom.com, greatcbdshop.com, elyxr.com, kratompoint.com, kures.co, distributor sites). Many are Shopify stores: try https://<store>/products.json and https://<store>/products/<handle>.json.
- Wayback Machine for dated evidence. The WebFetch tool cannot reach web.archive.org; use curl via Bash with header -A "kratom-sales/1.0" and --compressed. Index: https://web.archive.org/cdx/search/cdx?url=<domain>/products/&matchType=prefix&from=2022&to=2026&fl=timestamp,original&filter=statuscode:200&collapse=urlkey . Snapshot: https://web.archive.org/web/<timestamp>id_/<original url> .
- UPC lookups: search the 12-digit UPC (upc12 field) on the web and UPC databases. The UPC is a public product identifier and may be searched.

MATCHING
- Match on brand, then product form (tablet/chewable, shot, powder, gummy), dose (mg per tablet or per pack), pack count, and flavor. Record which of these matched. Note that catalog mg can be per tablet or per pack (e.g., 20 mg x 4 = 80 mg).
- Formulations can change over time under the same name. Record the date of your earliest evidence for the matched product and whether it covers the barcode's first_month of sales.

VERDICT per barcode (choose one)
- "7oh_documented": matched (brand + form + at least one of dose, pack, flavor, or UPC) to a specific listing or label that states 7-OH and/or pseudoindoxyl content.
- "non7oh_documented": matched to a specific listing or label that states its active content and it contains neither 7-OH nor pseudoindoxyl (e.g., Mitragyna speciosa leaf extract or mitragynine only).
- "7oh_likely": no specific match, but every documented product of this brand in this form and period is 7-OH/pseudoindoxyl.
- "non7oh_likely": no specific match, but the evidence points to a non-7-OH product.
- "unknown": evidence insufficient.

RULES
- READ ONLY for the project: do not create, edit, move or delete any project file. Scratch files only under <scratch folder outside the project>.
- Never send any sales data or project file contents to external services. Only product text (brand, description, flavor, dose) and the UPC may go into searches.
- Quote short evidence snippets verbatim and give URLs with dates (snapshot timestamp or page date). Never invent a URL; if a page could not be fetched, say so.
- Be efficient: search the brand's catalog once, then match all of its barcodes against it.
````

## Batch prompt (appended to the instructions)

````text
BATCH <batch id>. Barcodes (product catalog records; first_month/last_month are the months of first and last sale in our panel):
<one JSON record per barcode in the batch: the fields listed above>

Return one entry per barcode (all <number of barcodes>), using the batch_id "<batch id>".
````

## Reconciliation prompt (appended to the instructions)

````text
RECONCILIATION. Two models identified the same barcodes independently and disagreed on the ones below. For each, re-check the cited sources (and search further if needed), decide the final verdict, and say which model the evidence favors. Do not split the difference; follow the evidence.

DISPUTED BARCODES (catalog records):
<the catalog record of each disputed barcode, as JSON>

OPUS 5.5 ENTRIES:
<the Opus 5.5 entry for each disputed barcode, as JSON>

SONNET 5.5 ENTRIES:
<the Sonnet 5.5 entry for each disputed barcode, as JSON>

BRAND CATALOG SUMMARIES: Opus: <Opus brand catalog summary> || Sonnet: <Sonnet brand catalog summary>
````
