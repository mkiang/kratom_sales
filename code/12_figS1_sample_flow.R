## 12_figS1_sample_flow.R ----
##
## Plot the sample-flow diagram.
##
## Inputs:
##    - data/sample_flow.csv
## Outputs:
##    - plots/figS1_sample_flow.pdf
##    - plots/figS1_sample_flow.jpg

## Imports ----
library(tidyverse)
library(here)
library(fs)
library(ggtext)
library(glue)
source(here::here("code", "mk_nytimes.R"))

## Constants ----
FLOW_PATH <- here::here("data", "sample_flow.csv")
FIGURE_PDF_PATH <- here::here("plots", "figS1_sample_flow.pdf")
FIGURE_JPG_PATH <- here::here("plots", "figS1_sample_flow.jpg")
STAGE_Y <- c(30.6, 25.6, 20.6, 15.6, 10.6, 5.0)
STAGE_HALF_HEIGHT <- 0.95
STAGE_X <- 3
STAGE_HALF_WIDTH <- 2.95
EXCLUSION_XMIN <- 6.1
EXCLUSION_XMAX <- 12.0
EXCLUSION_HALF_HEIGHT <- c(1.55, 1.15, 1.55, 0.58, 1.55)
SPLIT_Y <- 1.05
SPLIT_HALF_HEIGHT <- 0.95
SPLIT_OFFSET <- 1.58
SPLIT_HALF_WIDTH <- 1.42
JUNCTION_Y <- 2.9
PAD_X <- 0.22
PAD_TOP <- 0.26
BULLET_INDENT <- 0.24
HEAD_HEIGHT <- 0.92
STAGE_DELIVERED <- "All point-of-sale records, January 2016 through July 2026"
STAGE_WINDOW <- "Panel within the period of interest"
STAGE_MERCHANDISE <- "Merchandise units"
STAGE_SCANNED <- "Units with a barcode identifier"
STAGE_CANDIDATES <- "Candidate kratom-related products"
STAGE_ANALYTIC <- "Final analytic sample of kratom-related sales"
SPLIT_7OH <- "7-OH products"
SPLIT_OTHER <- "All other kratom-related products"
DROP_WINDOW <- "Outside the period or area of interest"
DROP_EARLY <- "before July 2016, too sparse to form a series"
DROP_FINAL_MONTH <- "final month incomplete, July 1 to 22, 2026"
DROP_AREA <- "stores outside the 50 states and the District of Columbia"
DROP_NON_MERCHANDISE <- "Non-merchandise sales"
DROP_GASOLINE <- "gasoline, dispensed in gallons at the pump"
DROP_OTHER_NON_MERCHANDISE <-
    "all other, including lottery, money orders, gift cards and services"
DROP_IDENTIFIER <- "No product identifier"
DROP_DEPARTMENT_KEY <- "generic department key"
DROP_PLU <- "price look-up code"
DROP_UNREADABLE <- "barcode unreadable"
DROP_NON_KRATOM <- "Barcode is not a kratom-related product"
DROP_UNVALIDATED <- "Not verified"

## Infrastructure ----
fs::dir_create(here::here("plots"))

## Helper functions ----
return_count <- function(x) {
    prettyNum(round(x), big.mark = ",")
}

return_bullets <- function(items) {
    paste0("\u2022 ", items, collapse = "<br>")
}

return_counted <- function(n, noun) {
    sprintf(
        "%s %s",
        return_count(n),
        dplyr::if_else(n == 1, noun, sprintf("%ss", noun))
    )
}

## Data ----
flow_df <- readr::read_csv(FLOW_PATH, show_col_types = FALSE)

return_flow <- function(match_label, column) {
    flow_df[[column]][flow_df$label == match_label]
}

return_units <- function(match_label) {
    return_count(return_flow(match_label, "units"))
}

return_share <- function(match_label) {
    share <- 100 * return_flow(match_label, "units") /
        return_flow(match_label, "parent_units")
    if (share < 0.05) {
        return("<0.1%")
    }
    sprintf("%.1f%%", share)
}

return_store_months <- function(match_label) {
    return_count(return_flow(match_label, "store_months"))
}

## Box labels ----
label_delivered <- glue::glue(
    "**{STAGE_DELIVERED}**<br>",
    "{return_units(STAGE_DELIVERED)} units ",
    "in {return_count(return_flow(STAGE_DELIVERED, 'stores'))} stores"
)

label_window <- glue::glue(
    "**{STAGE_WINDOW}**<br>",
    "{return_units(STAGE_WINDOW)} units ",
    "in {return_count(return_flow(STAGE_WINDOW, 'stores'))} stores<br>",
    "{return_store_months(STAGE_WINDOW)} store-months"
)

label_merchandise <- glue::glue(
    "**{STAGE_MERCHANDISE}**<br>",
    "{return_units(STAGE_MERCHANDISE)} units ",
    "({return_share(STAGE_MERCHANDISE)}) ",
    "in {return_count(return_flow(STAGE_MERCHANDISE, 'stores'))} stores<br>",
    "{return_store_months(STAGE_MERCHANDISE)} store-months"
)

label_scanned <- glue::glue(
    "**{STAGE_SCANNED}**<br>",
    "{return_units(STAGE_SCANNED)} units ",
    "({return_share(STAGE_SCANNED)}) across ",
    "{return_count(return_flow(STAGE_SCANNED, 'barcodes'))} unique ",
    "barcodes<br>",
    "{return_store_months(STAGE_SCANNED)} store-months"
)

label_candidates <- glue::glue(
    "**{STAGE_CANDIDATES}**<br>",
    "{return_units(STAGE_CANDIDATES)} units ",
    "({return_share(STAGE_CANDIDATES)}) across ",
    "{return_count(return_flow(STAGE_CANDIDATES, 'barcodes'))} barcodes<br>",
    "in {return_count(return_flow(STAGE_CANDIDATES, 'stores'))} stores"
)

label_analytic <- glue::glue(
    "**{STAGE_ANALYTIC}**<br>",
    "{return_units(STAGE_ANALYTIC)} units ",
    "({return_share(STAGE_ANALYTIC)}) ",
    "in {return_count(return_flow(STAGE_ANALYTIC, 'stores'))} stores<br>",
    "{return_store_months(STAGE_ANALYTIC)} carrying store-months"
)

label_7oh <- glue::glue(
    "**{SPLIT_7OH}**<br>",
    "{return_units(SPLIT_7OH)} units ",
    "({return_share(SPLIT_7OH)})<br>",
    "{return_flow(SPLIT_7OH, 'barcodes')} barcodes, ",
    "{return_store_months(SPLIT_7OH)} store-months"
)

label_other <- glue::glue(
    "**{SPLIT_OTHER}**<br>",
    "{return_units(SPLIT_OTHER)} units ",
    "({return_share(SPLIT_OTHER)})<br>",
    "{return_flow(SPLIT_OTHER, 'barcodes')} barcodes, ",
    "{return_store_months(SPLIT_OTHER)} store-months"
)

head_window <- glue::glue(
    "**{DROP_WINDOW}**<br>",
    "{return_units(DROP_WINDOW)} units ",
    "({return_share(DROP_WINDOW)}), ",
    "{return_flow(DROP_WINDOW, 'months')} months"
)

body_window <- return_bullets(c(
    glue::glue(
        "Before July 2016 ",
        "({return_units(DROP_EARLY)} units, ",
        "{return_share(DROP_EARLY)})"
    ),
    glue::glue(
        "Incomplete final month ",
        "({return_units(DROP_FINAL_MONTH)} units, ",
        "{return_share(DROP_FINAL_MONTH)})"
    ),
    glue::glue(
        "Outside the 50 states and DC ",
        "({return_counted(return_flow(DROP_AREA, 'stores'), 'store')}, ",
        "{return_units(DROP_AREA)} units, ",
        "{return_share(DROP_AREA)})"
    )
))

head_non_merchandise <- glue::glue(
    "**{DROP_NON_MERCHANDISE}**<br>",
    "{return_units(DROP_NON_MERCHANDISE)} units ",
    "({return_share(DROP_NON_MERCHANDISE)})"
)

body_non_merchandise <- return_bullets(c(
    glue::glue(
        "Gasoline ",
        "({return_units(DROP_GASOLINE)} units, ",
        "{return_share(DROP_GASOLINE)})"
    ),
    glue::glue(
        "Other, eg lottery ",
        "({return_units(DROP_OTHER_NON_MERCHANDISE)} units, ",
        "{return_share(DROP_OTHER_NON_MERCHANDISE)})"
    )
))

head_identity <- glue::glue(
    "**{DROP_IDENTIFIER}**<br>",
    "{return_units(DROP_IDENTIFIER)} units ",
    "({return_share(DROP_IDENTIFIER)})"
)

body_identity <- return_bullets(c(
    glue::glue(
        "Generic department key, eg merchandise ",
        "({return_units(DROP_DEPARTMENT_KEY)} units, ",
        "{return_share(DROP_DEPARTMENT_KEY)})"
    ),
    glue::glue(
        "Price look-up code, eg coffee ",
        "({return_units(DROP_PLU)} units, ",
        "{return_share(DROP_PLU)})"
    ),
    glue::glue(
        "Barcode unreadable ",
        "({return_units(DROP_UNREADABLE)} units, ",
        "{return_share(DROP_UNREADABLE)})"
    )
))

head_nonkratom <- glue::glue(
    "**{DROP_NON_KRATOM}**<br>",
    "{return_units(DROP_NON_KRATOM)} units ",
    "({return_share(DROP_NON_KRATOM)}), ",
    "{return_count(return_flow(DROP_NON_KRATOM, 'barcodes'))} barcodes"
)

head_unvalidated <- glue::glue(
    "**{DROP_UNVALIDATED}**<br>",
    "{return_units(DROP_UNVALIDATED)} units ",
    "({return_share(DROP_UNVALIDATED)}), ",
    "{return_counted(return_flow(DROP_UNVALIDATED, 'barcodes'), 'barcode')}"
)

body_unvalidated <- flow_df |>
    dplyr::filter(
        kind == "exclusion_reason",
        step == return_flow(DROP_UNVALIDATED, "step"),
        barcodes > 0
    ) |>
    dplyr::mutate(
        item = glue::glue(
            "{stringr::str_to_sentence(label)} ",
            "({return_counted(barcodes, 'barcode')})"
        )
    ) |>
    dplyr::pull(item) |>
    return_bullets()

## Layout ----
n_stages <- length(STAGE_Y)

stage_df <- tibble::tibble(
    y = STAGE_Y,
    label = as.character(c(
        label_delivered,
        label_window,
        label_merchandise,
        label_scanned,
        label_candidates,
        label_analytic
    ))
)

exclusion_df <- tibble::tibble(
    y = (STAGE_Y[-n_stages] + STAGE_Y[-1]) / 2,
    half_height = EXCLUSION_HALF_HEIGHT,
    head = as.character(c(
        head_window,
        head_non_merchandise,
        head_identity,
        head_nonkratom,
        head_unvalidated
    )),
    body = c(
        body_window,
        body_non_merchandise,
        body_identity,
        NA_character_,
        body_unvalidated
    )
)

split_df <- tibble::tibble(
    x = c(STAGE_X - SPLIT_OFFSET, STAGE_X + SPLIT_OFFSET),
    label = as.character(c(label_7oh, label_other))
)

arrow_head <- ggplot2::arrow(
    length = ggplot2::unit(0.16, "cm"),
    type = "closed"
)

trunk_df <- tibble::tibble(
    x = STAGE_X,
    xend = STAGE_X,
    y = STAGE_Y[-n_stages] - STAGE_HALF_HEIGHT,
    yend = STAGE_Y[-1] + STAGE_HALF_HEIGHT
)

elbow_df <- tibble::tibble(
    x = STAGE_X,
    xend = EXCLUSION_XMIN,
    y = exclusion_df$y,
    yend = exclusion_df$y
)

## Plot ----
p_flow <- ggplot2::ggplot() +
    ggplot2::geom_segment(
        data = trunk_df,
        ggplot2::aes(x = x, xend = xend, y = y, yend = yend),
        arrow = arrow_head,
        linewidth = 0.4,
        color = "grey45"
    ) +
    ggplot2::geom_segment(
        data = elbow_df,
        ggplot2::aes(x = x, xend = xend, y = y, yend = yend),
        arrow = arrow_head,
        linewidth = 0.35,
        color = "grey55"
    ) +
    ggplot2::geom_segment(
        ggplot2::aes(
            x = STAGE_X,
            xend = STAGE_X,
            y = STAGE_Y[n_stages] - STAGE_HALF_HEIGHT,
            yend = JUNCTION_Y
        ),
        linewidth = 0.4,
        color = "grey45"
    ) +
    ggplot2::geom_segment(
        ggplot2::aes(
            x = split_df$x[1],
            xend = split_df$x[2],
            y = JUNCTION_Y,
            yend = JUNCTION_Y
        ),
        linewidth = 0.4,
        color = "grey45"
    ) +
    ggplot2::geom_segment(
        data = split_df,
        ggplot2::aes(
            x = x,
            xend = x,
            y = JUNCTION_Y,
            yend = SPLIT_Y + SPLIT_HALF_HEIGHT
        ),
        arrow = arrow_head,
        linewidth = 0.4,
        color = "grey45"
    ) +
    ggplot2::geom_rect(
        data = stage_df,
        ggplot2::aes(
            xmin = STAGE_X - STAGE_HALF_WIDTH,
            xmax = STAGE_X + STAGE_HALF_WIDTH,
            ymin = y - STAGE_HALF_HEIGHT,
            ymax = y + STAGE_HALF_HEIGHT
        ),
        fill = "grey94",
        color = "grey40",
        linewidth = 0.4
    ) +
    ggplot2::geom_rect(
        data = exclusion_df,
        ggplot2::aes(
            xmin = EXCLUSION_XMIN,
            xmax = EXCLUSION_XMAX,
            ymin = y - half_height,
            ymax = y + half_height
        ),
        fill = "white",
        color = "grey70",
        linewidth = 0.3
    ) +
    ggplot2::geom_rect(
        data = split_df,
        ggplot2::aes(
            xmin = x - SPLIT_HALF_WIDTH,
            xmax = x + SPLIT_HALF_WIDTH,
            ymin = SPLIT_Y - SPLIT_HALF_HEIGHT,
            ymax = SPLIT_Y + SPLIT_HALF_HEIGHT
        ),
        fill = "grey94",
        color = "grey40",
        linewidth = 0.4
    ) +
    ggtext::geom_richtext(
        data = stage_df,
        mapping = ggplot2::aes(x = STAGE_X, y = y, label = label),
        size = 4.0,
        hjust = 0.5,
        vjust = 0.5,
        color = "grey10",
        family = "Arial Narrow",
        lineheight = 1.15,
        fill = NA,
        label.color = NA,
        label.padding = ggplot2::unit(rep(0, 4), "pt")
    ) +
    ggtext::geom_richtext(
        data = exclusion_df,
        mapping = ggplot2::aes(
            x = EXCLUSION_XMIN + PAD_X,
            y = y + half_height - PAD_TOP,
            label = head
        ),
        size = 3.6,
        hjust = 0,
        vjust = 1,
        color = "grey20",
        family = "Arial Narrow",
        lineheight = 1.15,
        fill = NA,
        label.color = NA,
        label.padding = ggplot2::unit(rep(0, 4), "pt")
    ) +
    ggtext::geom_richtext(
        data = dplyr::filter(exclusion_df, !is.na(body)),
        mapping = ggplot2::aes(
            x = EXCLUSION_XMIN + PAD_X + BULLET_INDENT,
            y = y + half_height - PAD_TOP - HEAD_HEIGHT,
            label = body
        ),
        size = 3.6,
        hjust = 0,
        vjust = 1,
        color = "grey20",
        family = "Arial Narrow",
        lineheight = 1.15,
        fill = NA,
        label.color = NA,
        label.padding = ggplot2::unit(rep(0, 4), "pt")
    ) +
    ggtext::geom_richtext(
        data = split_df,
        mapping = ggplot2::aes(x = x, y = SPLIT_Y, label = label),
        size = 4.0,
        hjust = 0.5,
        vjust = 0.5,
        color = "grey10",
        family = "Arial Narrow",
        lineheight = 1.15,
        fill = NA,
        label.color = NA,
        label.padding = ggplot2::unit(rep(0, 4), "pt")
    ) +
    ggplot2::coord_cartesian(
        xlim = c(-0.2, 12.2),
        ylim = c(-0.3, 31.8),
        clip = "off"
    ) +
    ggplot2::labs(x = NULL, y = NULL) +
    mk_nytimes() +
    ggplot2::theme(
        axis.title.x = ggplot2::element_blank(),
        axis.title.y = ggplot2::element_blank(),
        axis.text.x = ggplot2::element_blank(),
        axis.text.y = ggplot2::element_blank(),
        axis.ticks = ggplot2::element_blank(),
        panel.grid.major = ggplot2::element_blank(),
        panel.grid.minor = ggplot2::element_blank(),
        panel.border = ggplot2::element_blank()
    )

## Save ----
ggplot2::ggsave(
    FIGURE_PDF_PATH,
    p_flow,
    scale = 1,
    width = 10.4,
    height = 14.2,
    device = grDevices::quartz,
    type = "pdf"
)

ggplot2::ggsave(
    FIGURE_JPG_PATH,
    p_flow,
    scale = 1,
    width = 10.4,
    height = 14.2,
    dpi = 600
)
