# `verification/`

This folder is part of [`kratom_sales`](https://github.com/mkiang/kratom_sales), the repository of reproducible code and aggregate data for our research letter, "[Kratom-Related Product Sales in Convenience Stores](https://doi.org/10.1001/jama.2026.24542)", in *JAMA*. The full citation is:

> Mann A, Elser H, Lembke A, Humphreys K, Kiang MV. Kratom-related product sales in convenience stores. *JAMA*. Published online December 16, 2026. doi:[10.1001/jama.2026.24542](https://doi.org/10.1001/jama.2026.24542)

Workspace for the external verification of candidate kratom-related barcodes, and for the double human review of that verification. Zipped together with the two verification tables it reads, `../data_private/coding/verified_gtins.csv` and `../data_private/coding/verified_gtin_sources.csv`, it is the verification package. Only this README and `prompts/` are in the public repository. The rest of the folder and both tables are shared on request with researchers who have data access from Dewey.

The analysis (`../code/05_apply_verification.R`) needs only a verification file in the expected format (see the root `README.md`). This folder documents how we made ours, but we note the code is agnostic to verification method. If other researchers prefer to manually code everything by hand instead of using AI, that is possible. Conversely, if researchers prefer to only use AI with no human verification that is also possible. We use both AI and human verification. 

## How the record was made

Each step that used an AI model has an example prompt in `prompts/`, based on the prompt we used. Project-specific details are removed, and local paths and the product data inserted for each batch are replaced by placeholders such as `<project>`. Some prompts predate parts of the **Standard** below (other flavors, pack sizes and display boxes, and leaf-extract alkaloid panels) and state an earlier rule. The record and the reviewers follow the **Standard**. These steps start from the candidate barcodes of eMethods Step 1: Steps 1 to 4 here make up eMethods Step 2 (web searches), Step 5 applies eMethods Step 3 (decision rules), and Steps 6 and 7 are eMethods Step 4 (human verification).

- **Step 1: identify each candidate.** Two models (Claude Opus 5.5 and Claude Sonnet 5.5) independently searched the web for the product behind each barcode and whether it contains 7-OH or mitragynine pseudoindoxyl. Opus 5.5 reconciled any barcode where they disagreed. Code saved a copy of each page they cited, as it did for the pages found in Steps 3 and 4.
    - *Example prompts:* `prompts/01_identify_7oh_flagged_products.md` (candidates flagged as 7-OH by brand) and `prompts/02_identify_unflagged_products.md` (the 82 not flagged).
- **Step 2: copy verbatim quotes.** A model chose one to three saved pages supporting each barcode's verdict and copied a quote from each. Code rejected any quote that is not an exact substring of its saved page.
    - *Example prompt:* `prompts/03_verified_quotes.md`.
- **Step 3: close the gaps.** For the 53 barcodes whose evidence fell short of the standard below, two models independently searched for a second independent site and a page showing the identical barcode. An author (MVK) also searched by hand in a web browser for hard-to-identify candidates; pages saved from Safari keep their `.webarchive`.
    - *Example prompt:* `prompts/04_second_source_search.md`.
- **Step 4: audit.** Two models each audited all 153 candidates from the saved pages alone, then cross-checked each other. Flagged barcodes, including every disagreement, went to an author (MVK). Follow-up searches, by hand and by an AI assistant with no fixed prompt, added a few pages.
    - *Example prompt:* `prompts/05_audit.md`.
- **Step 5: apply the standard.** Code recorded the SHA-256 of every cited page, checked every quote against its saved page, applied the standard below, and wrote the record the reviewers check (`records/`). It holds 144 of the 153 candidates (143 verified and 1 shown not to be kratom-related); the other 9 were not verified and leave the analysis. That code is not part of this folder.
- **Step 6: write the claims.** A model with no tools wrote, for each barcode, the reasoning behind each claim and what each page shows, with exact quotes from passages cut by code. These are the LLM notes the review app shows.
    - *Example prompt:* `prompts/06_claim_pass.md`.
- **Step 7: human review.** Two authors confirmed every claim that rests on a saved page, against that page, in the review app (see **Review workflow**). Claims settled by code need no review.

## Standard

- **Verified:** at least two independent sites state that the product contains kratom, 7-hydroxymitragynine, or mitragynine pseudoindoxyl, and at least one page shows the identical barcode for the same product.
    - A Wayback Machine copy counts as its original site.
    - The same product means the same brand, form and active ingredient. A page with a different flavor, pack count or strength still counts.
    - Pages about another pack size of the same product, or about its display box, count as content sources.
    - A laboratory report on the exact product counts as a content source.
    - A GS1 registry record that names only the company, or the barcode of a display box or case, does not show the barcode.
- **Contains 7-OH:** a page markets 7-OH as the product's active ingredient, with or without an amount (for example "Each tablet contains 30mg of 7-Hydroxymitragynine").
    - The alkaloid content of a kratom leaf extract does not count, whether given as a percentage or restated in milligrams (for example "7-OH-Mitragynine content – <2.5%" or "<0.05% 7-OH").
    - A store-wide warning does not count.
- **Contains mitragynine pseudoindoxyl:** the same standard as 7-OH, or a laboratory report on the exact product finds it (recorded as `yes_assay`).

## Contents

- `prompts/`: an example prompt for each AI step in **How the record was made**.
- `cached_webpages/`: a saved copy of every page cited in `../data_private/coding/verified_gtin_sources.csv`, named `<gtin>_<nn>_<site>.<ext>`.
    - Pages saved by hand in Safari also keep their `.webarchive`.
    - Each cited file's SHA-256 is in the sources table. Most of these are copyrighted third-party pages.
- `records/verified_gtins_pre_review.csv`: the record the reviewers check.
- `records/claims_pre_review.csv`: one row per claim (barcode, contains kratom, contains 7-OH, contains pseudoindoxyl, form), with its rule and a short reasoning written by an LLM and labeled as such in the app.
- `records/claim_rows_pre_review.csv`: one row per claim and page: the quote that page offers, the LLM's reading of it and a note.
- `records/claim_flags_pre_review.csv`: the LLM's notes on anything in a barcode's pages that a reviewer should check, shown in the app.
- `records/record_hashes.csv`, `records/record_inputs.csv`: each barcode's record hash in the current app and the SHA-256 of the files it was computed from, written by `build_review_app.R` so the claim-source table can tell current grades from stale ones without the saved pages.
- `review_app.html`: the review app, one offline page built by `build_review_app.R` from `review_app_template.html`. It embeds short passages of the saved pages.
- `review_overlay.json`: the retail catalog description, brand, product type and sub-product type of each barcode in the record, written by `build_review_app.R` for the reviewers to load into the app.
- `cut_passages.py`: finds every quote in its saved page and cuts the passages the app shows.
- `term_patterns.json`: the 7-OH, pseudoindoxyl, kratom and form patterns, read by the builder, the passage cutter and the app.
- `review_utils.R`: helpers shared by the builder and the merge.
- `grades/exports/`: each reviewer's exported grades, filed under the anonymous grader IDs `A` and `B` (only the `grader` column changes).
- `grades/adjudication.csv`, `grades/merge_report.csv`: written by `merge_grades.R`.

## Review workflow

1. **Build the app** from the project folder: `Rscript verification/build_review_app.R`.
    - *Requires:* python3, pdftotext, and the R packages tidyverse, here, fs, jsonlite, digest and pdftools.
    - It checks every saved page against its SHA-256, finds every quote in its saved page (and stops, naming the barcode, claim and page, if one is missing), writes `review_app.html`, and writes the retail catalog descriptions to `review_overlay.json`.
    - It stops, and says where, if the app would contain the tag "PDI" or a retail catalog description that no saved public page prints. The catalog check matches whole descriptions, so it catches a pasted description but not a paraphrase.
    - *Note:* without the private candidate list (`../data_private/coding/candidate_gtins.csv`, written by `03_classify_skus.R`), add `--no-leak-test`. The catalog check is skipped and no overlay is written.
2. **Send each reviewer the kit**, privately, and only to reviewers covered by the data use agreement: `review_app.html`, `review_overlay.json`, and the `cached_webpages/` folder (the `.webarchive` files can be left out; no claim needs them).
    - Nothing needs installing. The reviewer opens `review_app.html` in Chrome or Edge (Firefox and Safari: see the check below), clicks "Load catalog file" to pick `review_overlay.json`, and, to look at a saved page, "Load saved pages" to pick the `cached_webpages` folder.
    - The app makes no network request. Everything it shows is inside the file or in the files the reviewer picks, and saved pages run no scripts and load nothing from the web.
3. **Confirm**, each reviewer in their own browser profile, in one tab at a time. Enter your initials. For each claim, read the reasoning and each page's passage, then mark each page. A claim is confirmed as soon as its pages meet its rule; marking more pages is optional.
    - *Barcode identifies this product:* Supports / Does not support. Confirmed when 1 page supports.
    - *Contains kratom:* Supports / Does not support. Confirmed when pages on 2 different sites support. For the barcode recorded as not kratom-related, Supports means the page shows it is not kratom-related, and 1 page confirms.
    - *Contains 7-OH or pseudoindoxyl, recorded yes:* Supports / Does not support. Confirmed when 1 page supports.
    - *Contains 7-OH or pseudoindoxyl, recorded no:* Does not count / Counts. Confirmed when every page does not count.
    - *Form:* Supports / Does not support. Confirmed when 1 page supports.
    - Each reviewer sees a claim's pages in an order of their own, set by their initials, so two reviewers tend to confirm a claim on different pages. The agent's notes were written against the pages in file order, shown on each row as "page NN", so a note such as "second retailer" refers to the next page number, not the next row on screen.
    - Passages are cut by code from the SHA-256-checked saved pages; the reasoning and the notes are an LLM's and are what you are checking. "View in page" shows the saved page with the quote highlighted; "Open live page" opens it on the web, where it may have changed (the saved copy is authoritative).
    - Use **Not correct** (with a reason, and the corrected value for 7-OH, pseudoindoxyl and form) when the claim itself is wrong, and **Unsure** (with a note) when you cannot tell, including when the claim looks right but its pages do not show it. Claims marked "Settled by code" (no saved page mentions 7-OH or pseudoindoxyl) need nothing.
    - A claim is collapsed once it is confirmed or overridden; click its summary to open it again.
    - *Keys:* up and down arrows move between pages, `s` and `x` press the first and second page button, `v` views the page, `j` jumps to the next claim that still needs pages, left and right arrows move between barcodes, `n` jumps to the next unfinished barcode.
4. **Export** often (Export CSV) and send the file, or file it in `grades/exports/` after changing its `grader` column from the reviewer's initials to their anonymous ID (`A` or `B`).
    - After filing, `Rscript code/13_calculate_claim_sources.R` updates the reviewer counts in `../data/claim_sources.csv`.
    - Grades are kept in this browser only. Import CSV restores your own exports; rows graded under other initials are refused, and a barcode changed in the browser after the export keeps the browser's version, so import before you grade in a new browser.
    - When a rebuilt `review_app.html` arrives, export from the old one first. The new one carries over, from the same browser, every barcode whose record is unchanged, and says how many it carried over and how many must be confirmed again.
5. **Merge**: `Rscript verification/merge_grades.R` (same requirements as the build; add `--no-leak-test` without the private candidate list).
    - It stops if a reason, corrected value or adjudication field contains "PDI" or a retail catalog description.
    - Each reviewer's latest choice per page and latest override per claim count, and a claim counts as confirmed only when that reviewer's page choices meet its rule. The merge stops and lists any barcode with a claim that a reviewer has neither confirmed nor marked Not correct or Unsure.
    - Claims both reviewers agree on stand. Every other claim goes to `grades/adjudication.csv`, where the adjudicator fills `final_verdict` (`correct` or `not_correct`) and `final_value` (for 7-OH and pseudoindoxyl `yes_label` (yes, on label or listing), `yes_assay` (yes, lab assay only; pseudoindoxyl only) or `no`; for form `capsule`, `tablet`, `powder`, `drink`, `liquid_shot` or `unknown`), then re-runs the merge. `grades/merge_report.csv` says why any row is still pending. A filled decision stays with its pair of grades, so it applies again if a grade changes and changes back.
    - The merge writes `../data_private/coding/verified_gtins.csv`. A barcode whose barcode or kratom claim ends as not correct (agreed or adjudicated) gets status `not_confirmed_on_review` and leaves the analysis. A 7-OH, pseudoindoxyl or form claim that ends as not correct takes its corrected value.
    - The report also lists the claims settled by code and every page a reviewer rejected, with the reviewer's reason. A rejected page is either removed from the evidence before the final merge (both reviewers then confirm that barcode again) or kept, with the reason recorded.
    - Then re-run the pipeline from `05_apply_verification.R`, including `13_calculate_claim_sources.R`.

A change to a barcode's record, sources, claims or passages changes its record hash, which voids both reviewers' grades for that barcode.

## Before confirming in Firefox or Safari

Check once that:

- the passages show with the quote highlighted;
- Export CSV downloads a file;
- grades are still there after reloading the page;
- "Load saved pages" accepts the folder and "View in page" shows a page;
- a PDF opens from "View in page".
