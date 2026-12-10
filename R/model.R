# =============================================================================
# Contract Value Model: engine
# Every rule from the project write-up lives here, separate from the Shiny UI,
# so it can be tested and reused.
# =============================================================================

# ---- Default assumptions ----------------------------------------------------
default_assumptions <- function() {
  list(
    dollars_per_war  = 8.5,   # $M per WAR on the open market, year 1 (2027)
    inflation        = 0.03,  # annual salary inflation
    discount         = 0.08,  # annual discount rate
    min_salary       = 0.78,  # $M, pre-arbitration salary
    arb_pct          = c(0.25, 0.40, 0.60),  # share of market value, arb years 1-3
    growth           = 0.3,   # WAR added per year while under team control
    decline          = 0.5,   # WAR lost per year from the decline age on
    decline_age      = 30,    # infielders and outfielders
    decline_age_c    = 28,    # catchers
    horizon          = 14,    # longest contract the model will project (2027-2040)
    first_season     = 2027
  )
}

STATUS_LEVELS <- c("Pre-arb 1", "Pre-arb 2", "Pre-arb 3",
                   "Arb 1", "Arb 2", "Arb 3", "Free agent")

# ---- Service time -> where the next contract starts -------------------------
# 0-1 yrs: Pre-arb 1 | 1-2: Pre-arb 2 | 2-3: Pre-arb 3
# 3-4: Arb 1 | 4-5: Arb 2 | 5-6: Arb 3 | 6+: Free agent
# A player whose team is listed as "FA" is treated as a free agent.
start_index <- function(service, team = "") {
  if (isTRUE(toupper(team) == "FA") || service >= 6) return(7L)
  as.integer(floor(service)) + 1L
}

status_path <- function(service, team, n) {
  s <- start_index(service, team)
  STATUS_LEVELS[pmin(s + seq_len(n) - 1L, 7L)]
}

player_class <- function(service, team = "") {
  if (isTRUE(toupper(team) == "FA") || service >= 6) return("Free agent")
  if (service == 0) return("Prospect")
  if (service < 3)  return("Pre-arbitration")
  "Arbitration"
}

is_catcher <- function(position) toupper(trimws(position)) == "C"

# ---- WAR projection ---------------------------------------------------------
# Year 1 is the 2027 FanGraphs Depth Charts projection. Each later season:
#   at or past the decline age (30, catchers 28) -> lose `decline` WAR
#   otherwise, still pre-arb or arbitration      -> gain `growth` WAR
#   otherwise (would be a free agent)            -> flat
project_war <- function(war_2027, age_2027, position, service, team, a) {
  n      <- a$horizon
  status <- status_path(service, team, n)
  d_age  <- if (is_catcher(position)) a$decline_age_c else a$decline_age
  war    <- numeric(n)
  war[1] <- war_2027
  for (t in seq_len(n)[-1]) {
    age <- age_2027 + t - 1
    war[t] <- if (age >= d_age) {
      war[t - 1] - a$decline
    } else if (status[t] != "Free agent") {
      war[t - 1] + a$growth
    } else {
      war[t - 1]
    }
  }
  round(war, 1)
}

# ---- Contract length --------------------------------------------------------
# Mountain method: 2027-29 never decrease -> keep every year whose WAR is at
#   least the 2027 projection.
# Decline method: 2027-29 decrease at any point -> keep years until WAR falls
#   below 1.0.
# No caps: any player's contract can run up to the 14-year horizon.
contract_length <- function(war, service, team, a) {
  mountain <- war[2] >= war[1] && war[3] >= war[2]
  keep <- if (mountain) war >= war[1] else war >= 1.0
  n <- if (all(keep)) length(war) else which(!keep)[1] - 1L
  cls <- player_class(service, team)
  cap <- a$horizon
  list(
    years    = max(0L, min(n, cap)),
    method   = if (mountain) "Mountain" else "Decline to 1.0 WAR",
    capped   = n > cap,
    cap      = cap,
    class    = cls
  )
}

# ---- Club option years ------------------------------------------------------
# After the guaranteed years, add option years while WAR stays at or above the
# chosen threshold (3.0, 2.0 or 1.0). "none" adds nothing.
option_years <- function(war, guaranteed, threshold, horizon) {
  if (is.na(threshold) || guaranteed >= horizon) return(integer(0))
  idx <- integer(0)
  for (t in (guaranteed + 1):horizon) {
    if (war[t] >= threshold) idx <- c(idx, t) else break
  }
  idx
}

# Parse the spreadsheet's option text ("2035", "2035-2037") into contract years.
parse_option_years <- function(txt, first_season = 2027) {
  if (is.null(txt) || is.na(txt) || !nzchar(trimws(as.character(txt)))) return(integer(0))
  yrs <- as.integer(strsplit(as.character(txt), "-")[[1]])
  yrs <- if (length(yrs) == 2) seq(yrs[1], yrs[2]) else yrs
  as.integer(yrs - first_season + 1L)
}

# ---- Valuation table --------------------------------------------------------
# Market value_t = WAR_t x $/WAR x (1 + inflation)^(t-1)
# Team pays_t    = $0.78M pre-arb | 25/40/60% of market value in arb 1-3 |
#                  100% as a free agent
# Worth today_t  = Team pays_t / (1 + discount)^(t-1)   (year 1 is never discounted)
value_table <- function(war, years, service, team, a, opt_idx = integer(0),
                        age_2027 = NA) {
  all_idx <- c(seq_len(years), opt_idx)
  if (length(all_idx) == 0) return(NULL)
  status  <- status_path(service, team, max(all_idx))
  t       <- all_idx
  dpw     <- a$dollars_per_war * (1 + a$inflation)^(t - 1)
  mv      <- round(war[t] * dpw, 2)
  pays    <- mapply(function(s, m) {
    switch(s,
           "Pre-arb 1" = , "Pre-arb 2" = , "Pre-arb 3" = a$min_salary,
           "Arb 1" = a$arb_pct[1] * m,
           "Arb 2" = a$arb_pct[2] * m,
           "Arb 3" = a$arb_pct[3] * m,
           m)
  }, status[t], mv)
  df_fac  <- 1 / (1 + a$discount)^(t - 1)
  data.frame(
    Year         = t,
    Season       = a$first_season + t - 1,
    Age          = age_2027 + t - 1,
    Status       = status[t],
    Type         = ifelse(t <= years, "Guaranteed", "Club option"),
    WAR          = war[t],
    DollarsPerWAR = round(dpw, 2),
    MarketValue  = mv,
    TeamPays     = round(pays, 2),
    DiscountFactor = round(df_fac, 3),
    WorthToday   = round(pays * df_fac, 2),
    stringsAsFactors = FALSE
  )
}

# Readable version of the Worth Today formula, in the project's own notation.
worth_today_formula <- function(tbl) {
  g <- tbl[tbl$Type == "Guaranteed", ]
  if (nrow(g) == 0) return("")
  parts <- mapply(function(t, s) {
    den <- if (t == 1) "" else if (t == 2) "/1.08" else sprintf("/1.08^%d", t - 1)
    num <- switch(s,
                  "Pre-arb 1" = , "Pre-arb 2" = , "Pre-arb 3" = "0.78",
                  "Arb 1" = sprintf("MV%d x 0.25", t),
                  "Arb 2" = sprintf("MV%d x 0.40", t),
                  "Arb 3" = sprintf("MV%d x 0.60", t),
                  sprintf("MV%d", t))
    if (den == "") num else sprintf("(%s)%s", num, den)
  }, g$Year, g$Status)
  paste(parts, collapse = " + ")
}

# ---- Full valuation for one player ------------------------------------------
# war_override / years_override / options_override let the app reproduce the
# spreadsheet exactly ("My spreadsheet" mode) or apply exceptions such as
# Junior Caminero's 14-year deal.
value_player <- function(p, a, option_rule = "none",
                         war_override = NULL, years_override = NA,
                         options_override = NULL) {
  war <- project_war(p$war_2027, p$age, p$position, p$service, p$team, a)
  if (!is.null(war_override)) {
    k <- which(!is.na(war_override))
    war[k] <- war_override[k]
  }
  len <- contract_length(war, p$service, p$team, a)
  years <- if (!is.na(years_override)) as.integer(years_override) else len$years

  threshold <- switch(option_rule, "3.0" = 3, "2.0" = 2, "1.0" = 1, NA)
  opt_idx <- if (!is.null(options_override)) {
    options_override[options_override > years & options_override <= a$horizon]
  } else {
    option_years(war, years, threshold, a$horizon)
  }

  tbl <- value_table(war, years, p$service, p$team, a, opt_idx, p$age)
  g <- if (is.null(tbl)) NULL else tbl[tbl$Type == "Guaranteed", ]
  pv_factor <- if (years > 0) sum(1 / (1 + a$discount)^(seq_len(years) - 1)) else NA
  worth <- if (is.null(g) || nrow(g) == 0) 0 else sum(g$WorthToday)

  list(
    war          = war,
    years        = years,
    method       = len$method,
    rule_years   = len$years,
    capped       = len$capped,
    class        = len$class,
    start_status = STATUS_LEVELS[start_index(p$service, p$team)],
    table        = tbl,
    option_seasons = if (length(opt_idx)) a$first_season + opt_idx - 1 else integer(0),
    total_market = if (is.null(g)) 0 else round(sum(g$MarketValue), 2),
    worth_today  = round(worth, 2),
    flat_aav     = if (years > 0) round(worth / pv_factor, 2) else 0,
    flat_total   = if (years > 0) round(worth / pv_factor * years, 1) else 0,
    option_value = if (is.null(tbl)) 0 else round(sum(tbl$MarketValue[tbl$Type == "Club option"]), 2),
    option_worth = if (is.null(tbl)) 0 else round(sum(tbl$WorthToday[tbl$Type == "Club option"]), 2),
    formula      = if (is.null(tbl)) "" else worth_today_formula(tbl)
  )
}

# Club option blocks that cover more than one season. Junior Caminero: 8 guaranteed
# years (mountain method, 2027-2034), then a 2035 club option that, if exercised,
# keeps him for 6 more seasons (2035-2040). Same structure as Julio Rodriguez's deal.
CLUB_OPTION_BLOCKS <- list("Junior Caminero" = 2035:2040)
