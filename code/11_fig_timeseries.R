## 11_fig_timeseries.R ----
##
## Plot Figure: kratom sales over time and concentration by product.
##
## Inputs:
##    - data/estimands_long.csv
##    - data/joinpoint_intervals.csv
##    - data/joinpoint_band.csv
##    - data/concentration_by_year.csv
## Outputs:
##    - plots/fig1_timeseries.pdf
##    - plots/fig1_timeseries.jpg
##    - output/fig1_timeseries.csv

## Imports ----
library(tidyverse)
library(here)
library(patchwork)
library(fs)
library(ggblend)
library(ggsci)
library(ggtext)
library(scales)
source(here::here("code", "mk_nytimes.R"))

## Constants ----
ESTIMANDS_PATH <- here::here("data", "estimands_long.csv")
INTERVALS_PATH <- here::here("data", "joinpoint_intervals.csv")
BAND_PATH <- here::here("data", "joinpoint_band.csv")
CONCENTRATION_PATH <- here::here("data", "concentration_by_year.csv")
FIGURE_PDF_PATH <- here::here("plots", "fig1_timeseries.pdf")
FIGURE_JPG_PATH <- here::here("plots", "fig1_timeseries.jpg")
FIGURE_DATA_PATH <- here::here("output", "fig1_timeseries.csv")
CONFIG_PATH <- here::here("config.yml")

START_DATE <- as.Date(config::get("start_date", file = CONFIG_PATH))
END_DATE <- as.Date(config::get("end_date", file = CONFIG_PATH))
PALETTE <- ggsci::pal_jama()(7)
COLOR_KRATOM <- PALETTE[1]
COLOR_7OH <- PALETTE[4]
COLOR_SEGMENT <- "grey20"
LABEL_KRATOM <- "**All kratom-related products**"
LABEL_7OH <- "**7-OH products**"

HIGHLIGHT_YEARS <- c(2016, 2021, 2026)
OTHER_LABEL <- "Other years"
CROSSING <- 80
COLOR_YEARS <- c("2016" = "#00A1D5", "2021" = "#DF8F44", "2026" = "#6A6599")
COLOR_OTHER <- "grey55"
LEGEND_ORDER <- c(names(COLOR_YEARS), OTHER_LABEL)
LEGEND_COLORS <- c(COLOR_YEARS, stats::setNames(COLOR_OTHER, OTHER_LABEL))

## Infrastructure ----
fs::dir_create(here::here("plots"))
fs::dir_create(here::here("output"))

## Helper functions ----
return_series <- function(df, measure_name) {
    df |>
        dplyr::filter(
            measure == measure_name,
            stratum == "month",
            variant == "primary"
        ) |>
        dplyr::transmute(month = as.Date(stratum_value), estimate)
}

## Data ----
estimands_df <- readr::read_csv(
    ESTIMANDS_PATH,
    col_types = readr::cols(stratum_value = readr::col_character())
)

wide_df <- return_series(estimands_df, "kratom_units_per_rsm") |>
    dplyr::rename(rate = estimate) |>
    dplyr::left_join(
        return_series(estimands_df, "7oh_perc_kratom_units") |>
            dplyr::rename(share = estimate),
        by = "month"
    ) |>
    dplyr::mutate(units_7oh_per_rsm = rate * share / 100)

points_df <- dplyr::bind_rows(
    dplyr::transmute(wide_df, month, rate, key = LABEL_KRATOM),
    dplyr::transmute(wide_df, month, rate = units_7oh_per_rsm, key = LABEL_7OH)
)

intervals_df <- readr::read_csv(INTERVALS_PATH, show_col_types = FALSE)

breakpoints <- intervals_df |>
    dplyr::filter(stringr::str_starts(term, "breakpoint")) |>
    dplyr::arrange(estimate_month) |>
    dplyr::pull(estimate_month) |>
    as.Date()

slopes_df <- intervals_df |>
    dplyr::filter(stringr::str_starts(term, "slope")) |>
    dplyr::arrange(term)

edges <- c(START_DATE, breakpoints, END_DATE)
segment_labels <- sprintf(
    "%s - %s: %+.1f%% (%.1f, %.1f)",
    format(edges[-length(edges)], "%b %Y"),
    format(edges[-1], "%b %Y"),
    slopes_df$mpc,
    slopes_df$mpc_lower,
    slopes_df$mpc_upper
)

band_df <- readr::read_csv(BAND_PATH, show_col_types = FALSE) |>
    dplyr::transmute(month = month_key, fitted, fitted_lower, fitted_upper) |>
    dplyr::mutate(
        segment = findInterval(month, breakpoints) + 1L,
        key = segment_labels[segment]
    )

boundary_df <- band_df |>
    dplyr::group_by(segment) |>
    dplyr::slice_min(month, n = 1) |>
    dplyr::ungroup() |>
    dplyr::filter(segment > 1) |>
    dplyr::mutate(segment = segment - 1L, key = segment_labels[segment])

band_line_df <- dplyr::bind_rows(band_df, boundary_df) |>
    dplyr::arrange(key, month)

concentration_df <- readr::read_csv(
    CONCENTRATION_PATH,
    show_col_types = FALSE
) |>
    dplyr::mutate(year_label = as.character(calendar_year))

context_df <- concentration_df |>
    dplyr::filter(!calendar_year %in% HIGHLIGHT_YEARS)
highlight_df <- concentration_df |>
    dplyr::filter(calendar_year %in% HIGHLIGHT_YEARS)

crossing_df <- highlight_df |>
    dplyr::filter(cumulative_share >= CROSSING) |>
    dplyr::group_by(year_label) |>
    dplyr::slice_min(product_rank, n = 1) |>
    dplyr::ungroup() |>
    dplyr::mutate(cumulative_share = CROSSING)

## Panel A ----
volume_levels <- c(LABEL_KRATOM, segment_labels, LABEL_7OH)
volume_colors <- stats::setNames(
    c(
        COLOR_KRATOM,
        rep(COLOR_SEGMENT, length(segment_labels)),
        COLOR_7OH
    ),
    volume_levels
)

p_volume <- ggplot2::ggplot() +
    ggplot2::geom_ribbon(
        data = band_df,
        ggplot2::aes(month, ymin = fitted_lower, ymax = fitted_upper),
        fill = "grey30",
        alpha = 0.18
    ) +
    ggplot2::geom_line(
        data = band_line_df,
        ggplot2::aes(month, fitted, color = key, group = key),
        linewidth = 0.9
    ) +
    ggplot2::geom_point(
        data = points_df,
        ggplot2::aes(month, rate, color = key),
        size = 1.2,
        alpha = 0.75
    ) +
    ggplot2::scale_color_manual(
        values = volume_colors,
        breaks = volume_levels,
        limits = volume_levels,
        name = NULL
    ) +
    ggplot2::scale_x_date(
        date_breaks = "2 years",
        date_labels = "%Y",
        expand = ggplot2::expansion(mult = c(0.01, 0.02))
    ) +
    ggplot2::scale_y_continuous(
        limits = c(0, NA),
        breaks = seq(0, 30, 10),
        expand = ggplot2::expansion(mult = c(0.02, 0.03))
    ) +
    ggplot2::labs(x = NULL, y = "Units sold per reporting store-month") +
    ggplot2::guides(color = ggplot2::guide_legend(override.aes = list(
        shape = c(16, rep(NA, length(segment_labels)), 16),
        linetype = 0,
        linewidth = 0,
        size = c(2.6, rep(0, length(segment_labels)), 2.6),
        alpha = 1
    ))) +
    mk_nytimes(axis_text_size = 13, axis_title_size = 15) +
    ggplot2::theme(
        legend.position = "inside",
        legend.position.inside = c(0.015, 0.98),
        legend.justification = c(0, 1),
        legend.text = ggtext::element_markdown(size = 12),
        legend.key.height = ggplot2::unit(15, "pt"),
        legend.background = ggplot2::element_rect(
            fill = "white",
            color = "grey85",
            linewidth = 0.3
        ),
        legend.key = ggplot2::element_rect(fill = "white", color = NA),
        legend.margin = ggplot2::margin(5, 8, 5, 8)
    )

## Panel B ----
p_concentration <- ggplot2::ggplot() +
    (
        ggplot2::geom_step(
            data = context_df,
            ggplot2::aes(
                product_share,
                cumulative_share,
                group = calendar_year,
                color = OTHER_LABEL
            ),
            alpha = 0.4,
            linewidth = 0.5,
            direction = "hv",
            show.legend = TRUE
        ) |>
            ggblend::blend("multiply")
    ) +
    (
        ggplot2::geom_step(
            data = highlight_df,
            ggplot2::aes(product_share, cumulative_share, color = year_label),
            linewidth = 0.9,
            direction = "hv"
        ) |>
            ggblend::copy_over()
    ) +
    ggplot2::geom_point(
        data = crossing_df,
        ggplot2::aes(product_share, cumulative_share),
        color = "white",
        size = 3.6,
        show.legend = FALSE
    ) +
    ggplot2::geom_point(
        data = crossing_df,
        ggplot2::aes(product_share, cumulative_share, color = year_label),
        size = 2.6,
        show.legend = FALSE
    ) +
    ggplot2::scale_x_continuous(
        limits = c(0, 100),
        breaks = seq(0, 100, 25),
        labels = scales::label_percent(scale = 1),
        expand = ggplot2::expansion(mult = c(0.01, 0.02))
    ) +
    ggplot2::scale_y_continuous(
        limits = c(0, 100),
        breaks = seq(20, 100, 20),
        labels = scales::label_percent(scale = 1),
        oob = scales::oob_squish,
        expand = ggplot2::expansion(mult = c(0.01, 0.02))
    ) +
    ggplot2::scale_color_manual(
        values = LEGEND_COLORS,
        breaks = LEGEND_ORDER,
        limits = LEGEND_ORDER,
        name = "Year"
    ) +
    ggplot2::labs(
        x = "Percent of unique kratom-related products, ranked by units sold",
        y = "Cumulative share of kratom-related units sold"
    ) +
    ggplot2::guides(color = ggplot2::guide_legend(override.aes = list(
        alpha = 1,
        linewidth = c(0.9, 0.9, 0.9, 0.5)
    ))) +
    mk_nytimes(axis_text_size = 13, axis_title_size = 15) +
    ggplot2::theme(
        legend.position = "inside",
        legend.position.inside = c(0.98, 0.02),
        legend.justification = c(1, 0),
        legend.text = ggplot2::element_text(size = 12),
        legend.title = ggplot2::element_text(size = 12)
    )

fig1 <- patchwork::wrap_plots(p_volume, p_concentration, nrow = 1)

## Save ----
ggplot2::ggsave(
    FIGURE_PDF_PATH,
    fig1,
    scale = 1,
    width = 12,
    height = 5,
    device = grDevices::quartz,
    type = "pdf"
)

ggplot2::ggsave(
    FIGURE_JPG_PATH,
    fig1,
    scale = 1,
    width = 12,
    height = 5,
    dpi = 600
)

figure_data_df <- wide_df |>
    dplyr::left_join(
        dplyr::select(band_df, month, fitted, fitted_lower, fitted_upper),
        by = "month"
    ) |>
    dplyr::arrange(month)

readr::write_csv(figure_data_df, FIGURE_DATA_PATH)
