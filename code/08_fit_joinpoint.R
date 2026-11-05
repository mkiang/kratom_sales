## 08_fit_joinpoint.R ----
##
## Fit the joinpoint model
##
## Inputs:
##    - data/estimands_long.csv
## Outputs:
##    - data/joinpoint_band.csv
##    - data/joinpoint_intervals.csv
##    - data/joinpoint_selection.csv

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(segmented)
library(lubridate)

## Constants ----
CONFIG_PATH <- here::here("config.yml")
START_DATE <- as.Date(config::get("start_date", file = CONFIG_PATH))
R_SEED <- config::get("r_seed", file = CONFIG_PATH)
ESTIMANDS_PATH <- here::here("data", "estimands_long.csv")
BAND_PATH <- here::here("data", "joinpoint_band.csv")
INTERVALS_PATH <- here::here("data", "joinpoint_intervals.csv")
SELECTION_PATH <- here::here("data", "joinpoint_selection.csv")
JOINPOINT_KMAX <- 4L

## Infrastructure ----
fs::dir_create(here::here("data"))

## Helper functions ----
calculate_percent_change <- function(log_change) {
    100 * (exp(log_change) - 1)
}

return_joinpoint_result <- function(input_df, seed) {
    base_fit <- stats::lm(
        log_rate ~ month_index,
        data = input_df,
        weights = weight
    )

    set.seed(seed)
    fit <- segmented::selgmented(
        base_fit,
        seg.Z = ~month_index,
        Kmax = JOINPOINT_KMAX,
        type = "bic",
        msg = FALSE
    )
    set.seed(NULL)

    n_breaks <- nrow(fit$psi)

    selection_df <- purrr::map(0:JOINPOINT_KMAX, function(k) {
        k_fit <- if (k == 0) {
            base_fit
        } else {
            try(
                segmented::segmented(base_fit, seg.Z = ~month_index, npsi = k),
                silent = TRUE
            )
        }
        tibble::tibble(
            n_breakpoints = k,
            bic = if (inherits(k_fit, "try-error")) {
                NA_real_
            } else {
                stats::BIC(k_fit)
            }
        )
    }) |>
        purrr::list_rbind() |>
        dplyr::mutate(selected = dplyr::row_number() == which.min(bic))

    list(
        selection = selection_df,
        fit = fit,
        n_breaks = n_breaks
    )
}

## Length-weighted mean of the pre-peak slopes, with a delta-method SE.
return_ampc <- function(fit, critical_value) {
    n_breaks <- nrow(fit$psi)
    slope_terms <- c(
        "month_index",
        sprintf("U%d.month_index", seq_len(n_breaks))
    )
    coefs <- stats::coef(fit)[slope_terms]
    covariance <- stats::vcov(fit)[slope_terms, slope_terms]

    slope_map <- matrix(0, nrow = n_breaks + 1L, ncol = n_breaks + 1L)
    slope_map[lower.tri(slope_map, diag = TRUE)] <- 1
    segment_slope <- as.numeric(slope_map %*% coefs)
    segment_cov <- slope_map %*% covariance %*% t(slope_map)

    rising <- seq_len(n_breaks)
    rising_length <- diff(c(0, sort(fit$psi[, "Est."])))
    weight <- rising_length / sum(rising_length)

    combined <- sum(weight * segment_slope[rising])
    combined_se <- sqrt(as.numeric(
        t(weight) %*% segment_cov[rising, rising] %*% weight
    ))

    tibble::tibble(
        term = "ampc_rising",
        estimate = combined,
        estimate_lower = combined - critical_value * combined_se,
        estimate_upper = combined + critical_value * combined_se,
        mpc = calculate_percent_change(combined),
        mpc_lower = calculate_percent_change(
            combined - critical_value * combined_se
        ),
        mpc_upper = calculate_percent_change(
            combined + critical_value * combined_se
        )
    )
}

## Data ----
estimands_df <- readr::read_csv(
    ESTIMANDS_PATH,
    col_types = readr::cols(stratum_value = readr::col_character())
)

monthly_df <- estimands_df |>
    dplyr::filter(
        measure == "kratom_units_per_rsm",
        stratum == "month",
        variant == "primary"
    )

joinpoint_input_df <- monthly_df |>
    dplyr::filter(estimate > 0) |>
    dplyr::transmute(
        month_key = as.Date(stratum_value),
        month_index = as.integer(round(
            lubridate::interval(START_DATE, month_key) / months(1)
        )),
        log_rate = log(estimate),
        weight = denominator
    ) |>
    dplyr::arrange(month_index)

## The fit ----
joinpoint_result <- return_joinpoint_result(joinpoint_input_df, R_SEED)

## Intervals ----
primary_fit <- joinpoint_result$fit
n_breaks <- joinpoint_result$n_breaks

breakpoint_confint <- segmented::confint.segmented(
    primary_fit,
    method = "delta"
)

slope_matrix <- segmented::slope(primary_fit)$month_index

prediction <- stats::predict(
    primary_fit,
    newdata = joinpoint_input_df,
    se.fit = TRUE
)

critical_value <- stats::qnorm(0.975)
margin <- critical_value * prediction$se.fit

band_df <- joinpoint_input_df |>
    dplyr::transmute(
        month_key,
        month_index,
        fitted = exp(prediction$fit),
        fitted_lower = exp(prediction$fit - margin),
        fitted_upper = exp(prediction$fit + margin)
    )

breakpoint_interval_df <- tibble::tibble(
    term = sprintf("breakpoint_%d", seq_len(n_breaks)),
    estimate = as.numeric(breakpoint_confint[, 1]),
    estimate_lower = as.numeric(breakpoint_confint[, 2]),
    estimate_upper = as.numeric(breakpoint_confint[, 3])
) |>
    dplyr::mutate(
        estimate_month = START_DATE %m+% months(round(estimate)),
        lower_month = START_DATE %m+% months(round(estimate_lower)),
        upper_month = START_DATE %m+% months(round(estimate_upper))
    )

slope_interval_df <- tibble::tibble(
    term = sprintf("slope_segment_%d", seq_len(nrow(slope_matrix))),
    estimate = as.numeric(slope_matrix[, "Est."]),
    estimate_lower = as.numeric(slope_matrix[, "CI(95%).l"]),
    estimate_upper = as.numeric(slope_matrix[, "CI(95%).u"])
) |>
    dplyr::mutate(
        mpc = calculate_percent_change(estimate),
        mpc_lower = calculate_percent_change(estimate_lower),
        mpc_upper = calculate_percent_change(estimate_upper)
    )

ampc_row <- return_ampc(primary_fit, critical_value)

interval_df <- dplyr::bind_rows(
    breakpoint_interval_df,
    slope_interval_df,
    ampc_row
) |>
    dplyr::select(
        term,
        estimate,
        estimate_lower,
        estimate_upper,
        estimate_month,
        lower_month,
        upper_month,
        mpc,
        mpc_lower,
        mpc_upper
    ) |>
    dplyr::mutate(n_breakpoints = n_breaks)

## Save ----
readr::write_csv(band_df, BAND_PATH)
readr::write_csv(interval_df, INTERVALS_PATH)
readr::write_csv(joinpoint_result$selection, SELECTION_PATH)
