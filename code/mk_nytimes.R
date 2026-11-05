## mk_nytimes.R ----
##
## Publication theme for every figure.
##
## Inputs:
##    --
## Outputs:
##    --

## Imports ----
library(ggplot2)

## Helper functions ----
mk_nytimes <- function(
    ...,
    b_size = 12,
    axis_text_size = 10,
    axis_title_size = 12,
    title_size = 15,
    facet_text_size = 10
) {
    c_bg <- "white"
    c_grid <- "grey80"
    c_btext <- "grey5"
    c_mtext <- "grey30"

    ggplot2::theme_bw(base_size = b_size, base_family = "Arial Narrow") +
        ggplot2::theme(
            panel.background = ggplot2::element_rect(
                fill = c_bg,
                color = c_bg
            ),
            plot.background = ggplot2::element_rect(fill = c_bg, color = c_bg),
            panel.border = ggplot2::element_rect(color = c_grid, fill = NA)
        ) +
        ggplot2::theme(
            panel.grid.major = ggplot2::element_line(
                color = c_grid,
                linewidth = .25
            ),
            panel.grid.minor = ggplot2::element_blank(),
            axis.ticks = ggplot2::element_blank()
        ) +
        ggplot2::theme(
            legend.position = "inside",
            legend.position.inside = c(0, 1),
            legend.justification = c(0, 1),
            legend.key = ggplot2::element_rect(fill = NA, color = NA),
            legend.background = ggplot2::element_rect(
                fill = "transparent",
                color = NA
            ),
            legend.text = ggplot2::element_text(color = c_mtext)
        ) +
        ggplot2::theme(
            plot.title = ggplot2::element_text(
                color = c_btext,
                vjust = 1.25,
                face = "bold",
                size = title_size
            ),
            axis.text = ggplot2::element_text(
                size = axis_text_size,
                color = c_mtext
            ),
            axis.title.x = ggplot2::element_text(
                size = axis_title_size,
                color = c_mtext,
                hjust = 1
            ),
            axis.title.y = ggplot2::element_text(
                size = axis_title_size,
                color = c_mtext,
                hjust = 1
            )
        ) +
        ggplot2::theme(
            strip.background = ggplot2::element_rect(
                fill = c_bg,
                color = c_btext
            ),
            strip.text = ggplot2::element_text(
                size = facet_text_size,
                color = c_btext
            )
        ) +
        ggplot2::theme(
            plot.margin = ggplot2::unit(c(0.35, 0.2, 0.3, 0.35), "cm")
        ) +
        ggplot2::theme(...)
}
