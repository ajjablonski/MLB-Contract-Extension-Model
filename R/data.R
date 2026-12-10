# =============================================================================
# Data loading: reads the two project spreadsheets into tidy data frames.
# =============================================================================
suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
})

num <- function(x) suppressWarnings(as.numeric(x))

# Players expected to sign (Sheet1 of contract_value_with_model.xlsx).
load_targets <- function(path) {
  s1 <- read_excel(path, sheet = 1)
  war_cols <- c("2027 WAR Projection", "2028 WAR Projection", "2029 WAR Projection",
                as.character(2030:2040))
  war_mat <- sapply(war_cols, function(cn) num(s1[[cn]]))
  if (is.null(dim(war_mat))) war_mat <- matrix(war_mat, nrow = 1)

  t1 <- tibble(
    player     = trimws(s1$Player),
    age        = num(s1$`Age in 2027`),
    team       = trimws(s1$Team),
    position   = trimws(s1$Position),
    service    = num(s1$`Years of Service`),
    war_2027   = war_mat[, 1],
    sheet_war  = lapply(seq_len(nrow(war_mat)), function(i) unname(war_mat[i, ])),
    sheet_years = num(s1$`Projected Contract Length (years)`),
    sheet_total_market = num(s1$`Total Market Value (million $)`),
    sheet_worth_today  = num(s1$`Worth Today (million $)`),
    sheet_options      = as.character(s1$`Club Options`),
    source     = "Modeled in spreadsheet"
  ) %>% filter(!is.na(player), !is.na(war_2027))

  t1
}

# Players who already signed extensions before or during arbitration.
load_signed <- function(path) {
  s <- read_excel(path, sheet = 1)
  war_cols <- paste(2027:2039, "WAR Projection")
  war_cols <- war_cols[war_cols %in% names(s)]
  war_mat <- sapply(war_cols, function(cn) num(s[[cn]]))

  tibble(
    player      = trimws(s$Player),
    age         = num(s$`Age in 2027`),
    team        = trimws(s$Team),
    position    = trimws(s$Position),
    years       = num(s$`Contract Length (years)`),
    value       = num(s$`Contract Value (million $)`),
    first_year  = num(s$`First year of contract`),
    opt_out     = as.character(s$`Opt-Out or Vesting Options`),
    club_options = as.character(s$`Club Options`),
    player_options = as.character(s$`Player Options`),
    service     = num(s$`Years of Service`),
    war_remaining = lapply(seq_len(nrow(war_mat)), function(i) {
      w <- unname(war_mat[i, ]); w[!is.na(w)]
    })
  ) %>%
    filter(!is.na(player)) %>%
    mutate(
      aav = round(value / years, 2),
      last_year = first_year + years - 1,
      years_left = pmax(0, last_year - 2026),
      # Service time at the start of the deal, estimated from current service:
      # one year of service per season played since the deal began.
      service_at_start = pmax(0, round(service - pmax(0, 2026 - first_year + 1), 3)),
      # Every deal here is an extension, so none was signed at free agency. A deal
      # that starts with 6+ years of service (Betts, Lindor, Guerrero Jr.) was signed
      # during the final arbitration year and begins the next season, buying out all
      # of the player's free-agent years.
      start_status = vapply(service_at_start, function(s)
        if (s >= 6) "Free agency (signed in final arb year)"
        else STATUS_LEVELS[start_index(s, "")], character(1)),
      stage = case_when(service_at_start < 3 ~ "Pre-arbitration extension",
                        service_at_start < 6 ~ "Arbitration extension",
                        TRUE ~ "Veteran free-agent extension")
    )
}
