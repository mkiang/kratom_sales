## utils.R ----

## Imports ----
library(httr2)
library(tibble)
library(purrr)
library(fs)

## Constants ----
DEWEY_USER_AGENT <- "prevalence-7oh/1.0"
DEWEY_MAX_TRIES <- 5
DEWEY_RETRY_STATUS <- c(408, 425, 429, 500, 502, 503, 504)

## Helper functions ----
return_dewey_request <- function(
    url,
    api_key = NULL,
    user_agent = DEWEY_USER_AGENT,
    max_tries = DEWEY_MAX_TRIES,
    low_speed_limit = 1024,
    low_speed_time = 120
) {
    dewey_req <- httr2::request(url) |>
        httr2::req_user_agent(user_agent) |>
        httr2::req_options(
            low_speed_limit = low_speed_limit,
            low_speed_time = low_speed_time
        ) |>
        httr2::req_retry(
            max_tries = max_tries,
            retry_on_failure = TRUE,
            is_transient = function(resp) {
                httr2::resp_status(resp) %in% DEWEY_RETRY_STATUS
            }
        )

    if (!is.null(api_key)) {
        dewey_req <- httr2::req_headers(
            dewey_req,
            `X-API-KEY` = api_key,
            .redact = "X-API-KEY"
        )
    }

    dewey_req
}

get_dewey_links <- function(
    endpoint,
    api_key,
    page = 1L,
    max_tries = DEWEY_MAX_TRIES
) {
    return_dewey_request(endpoint, api_key = api_key, max_tries = max_tries) |>
        httr2::req_url_query(page = page) |>
        httr2::req_perform() |>
        httr2::resp_body_json()
}

get_dewey_manifest <- function(
    endpoint,
    api_key,
    table_name,
    max_tries = DEWEY_MAX_TRIES
) {
    page <- 1L
    pages_list <- list()

    repeat {
        resp_list <- get_dewey_links(
            endpoint,
            api_key = api_key,
            page = page,
            max_tries = max_tries
        )
        links <- resp_list$download_links

        if (length(links) == 0) {
            break
        }

        pages_list[[page]] <- tibble::tibble(
            table_name = table_name,
            file_name = purrr::map_chr(links, "file_name"),
            file_size_bytes = purrr::map_dbl(links, "file_size_bytes"),
            partition_key = purrr::map_chr(
                links,
                "partition_key",
                .default = NA_character_
            ),
            modified_at = purrr::map_chr(
                links,
                "modified_at",
                .default = NA_character_
            ),
            expires_at = resp_list$expires_at,
            link = purrr::map_chr(links, "link")
        )

        if (page >= resp_list$total_pages) {
            break
        }
        page <- page + 1L
    }

    purrr::list_rbind(pages_list)
}

download_dewey_file <- function(
    url,
    dest,
    expected_bytes,
    user_agent = DEWEY_USER_AGENT,
    max_tries = DEWEY_MAX_TRIES
) {
    fs::dir_create(fs::path_dir(dest))
    tmp_path <- fs::file_temp(tmp_dir = fs::path_dir(dest), ext = "tmp")
    on.exit(
        if (fs::file_exists(tmp_path)) {
            fs::file_delete(tmp_path)
        },
        add = TRUE
    )

    return_dewey_request(
        url,
        user_agent = user_agent,
        max_tries = max_tries
    ) |>
        httr2::req_perform(path = tmp_path)

    written_bytes <- as.numeric(fs::file_size(tmp_path))

    if (written_bytes != expected_bytes) {
        stop(
            sprintf(
                "%s: got %.0f bytes, manifest says %.0f.",
                dest,
                written_bytes,
                expected_bytes
            )
        )
    }

    fs::file_move(tmp_path, dest)
}
