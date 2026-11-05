# Example prompt, Step 2: copy verbatim quotes from saved pages

- **Run:** 2026-10-15. Sonnet 5.5 (medium), one agent per brand batch, with no web access.
- **Input:** each barcode's final verdict from Step 1 and plain-text copies of the pages already saved.
- **Returned per barcode:** matched product, one to three quotes (URL, file, page date, quote), whether the quotes support the verdict, and a note. Code then rejected any quote that is not an exact substring of its saved page.

## Prompt

````text
You are preparing an evidence table for a set of retail barcodes. Each barcode below already has a FINAL verdict on whether the product contains 7-hydroxymitragynine (7-OH) and/or mitragynine pseudoindoxyl, decided in an earlier step by two models. Your job is only to document it with verbatim quotes from pages we already saved. Do not re-decide the verdict and do not browse the web.

INPUT: read these batch files (JSON arrays of barcodes): <batch file(s)>
Each barcode has: gtin, upc12, brand, catalog_description, final_verdict, final_compound, matched_product_note, and sources. Each source has url, cited_date, agent_quote (what an earlier model claimed the page says; may be paraphrased), and text_file (a plain-text copy of the saved page) or a note that it was not saved or is a local file.

FOR EACH BARCODE
1. Choose 1 to 3 sources that best support the final verdict and compound. Prefer, in order: a page that lists this exact UPC (upc12) next to the product; a page naming the same brand, form, dose, pack or flavor with its active ingredient; a lab report. For 7-OH/pseudoindoxyl verdicts the quote should name the compound and ideally the dose. For non-7-OH verdicts (non7oh_documented/non7oh_likely) the quote should state the active content (kratom leaf, kratom extract, mitragynine) or identify the product. A UPC-match quote and a content quote from different pages together are ideal.
2. Open the text_file (use Grep with the UPC, the compound name, or words from agent_quote, then Read around the hit) and COPY a quote of 20-300 characters EXACTLY as it appears in that file, including punctuation and capitalization. Do not paraphrase, join separate passages with "...", or fix typos. A script will reject any quote that is not an exact substring of the file.
3. Local sources (url starting "LOCAL:") point at files under <project>/data_raw/ (Hill 2025 catalog CSV, FDA warning letter HTML). You may quote those files directly; give the file path in "file".
4. page_date: for web.archive.org urls use the 14-digit timestamp's date; otherwise use a date printed on the page if there is one, else "undated".
5. matched_product: a short clean product name from the source.
6. support_ok=false with a note if the saved pages do not support the final verdict or compound (for example, a saved page now shows a different product). Do not change the verdict.
Skip nothing: return one entry per barcode in the batch file(s), using the exact gtin strings. Do not create or edit any project file.
````
