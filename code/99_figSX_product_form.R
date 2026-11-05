## 99_figSX_product_form.R ----
##
## Plot kratom-related units by product form and year.
##
## Inputs:
##    - data/product_form_by_year.csv
## Outputs:
##    - plots/figSX_product_form.pdf
##    - plots/figSX_product_form.jpg

## Imports ----
library(tidyverse)
library(here)
library(patchwork)
library(fs)
library(ggsci)
library(scales)
source(here::here("code", "mk_nytimes.R"))

## Constants ----
FORM_PATH <- here::here("data", "product_form_by_year.csv")
FIGURE_PDF_PATH <- here::here("plots", "figSX_product_form.pdf")
FIGURE_JPG_PATH <- here::here("plots", "figSX_product_form.jpg")

PALETTE <- ggsci::pal_jama()(7)
FORM_LABELS <- c(
    liquid_shot = "Liquid shot",
    tablet = "Tablet",
    capsule = "Capsule",
    powder = "Powder",
    drink = "Drink",
    unknown = "Unknown"
)
FORM_COLORS <- c(
    liquid_shot = PALETTE[1],
    tablet = PALETTE[4],
    capsule = PALETTE[3],
    powder = PALETTE[5],
    drink = PALETTE[2],
    unknown = "grey75"
)
PARTIAL_YEAR_LABELS <- c(    ## CHANGE THIS IF YOU EXTEND DATA
    "2016" = "2016\n(Jul-Dec)",
    "2026" = "2026\n(Jan-Jun)"
)

## Infrastructure ----
fs::dir_create(here::here("plots"))

## Data ----
form_df <- readr::read_csv(FORM_PATH, show_col_types = FALSE) |>
    dplyr::mutate(
        product_form = factor(product_form, levels = names(FORM_LABELS)),
        year_label = dplyr::coalesce(
            unname(PARTIAL_YEAR_LABELS[as.character(calendar_year)]),
            as.character(calendar_year)
        ),
        year_label = forcats::fct_reorder(year_label, calendar_year)
    )

## Panel A ----
p_rate <- ggplot2::ggplot(
    form_df,
    ggplot2::aes(year_label, units_per_rsm, fill = product_form)
) +
    ggplot2::geom_col(
        position = ggplot2::position_stack(reverse = TRUE),
        width = 0.75
    ) +
    ggplot2::scale_fill_manual(
        values = FORM_COLORS,
        labels = FORM_LABELS,
        name = NULL
    ) +
    ggplot2::scale_y_continuous(
        expand = ggplot2::expansion(mult = c(0, 0.03))
    ) +
    ggplot2::labs(x = NULL, y = "Units sold per reporting store-month") +
    mk_nytimes(axis_text_size = 13, axis_title_size = 15)

## Panel B ----
p_share <- ggplot2::ggplot(
    form_df,
    ggplot2::aes(year_label, perc_kratom_units, fill = product_form)
) +
    ggplot2::geom_col(
        position = ggplot2::position_stack(reverse = TRUE),
        width = 0.75
    ) +
    ggplot2::scale_fill_manual(
        values = FORM_COLORS,
        labels = FORM_LABELS,
        name = NULL
    ) +
    ggplot2::scale_y_continuous(
        breaks = seq(0, 100, 25),
        labels = scales::label_percent(scale = 1),
        expand = ggplot2::expansion(mult = c(0, 0.01))
    ) +
    ggplot2::labs(x = NULL, y = "Share of kratom-related units sold") +
    mk_nytimes(axis_text_size = 13, axis_title_size = 15)

fig <- patchwork::wrap_plots(p_rate, p_share, nrow = 1, guides = "collect") &
    ggplot2::guides(fill = ggplot2::guide_legend(nrow = 1)) &
    ggplot2::theme(
        legend.position = "bottom",
        legend.text = ggplot2::element_text(size = 12)
    )

## Save ----
ggplot2::ggsave(
    FIGURE_PDF_PATH,
    fig,
    scale = 1,
    width = 12,
    height = 5.5,
    device = grDevices::quartz,
    type = "pdf"
)

ggplot2::ggsave(
    FIGURE_JPG_PATH,
    fig,
    scale = 1,
    width = 12,
    height = 5.5,
    dpi = 600
)
