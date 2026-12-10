# =============================================================================
# MLB Contract Extension Model
# Anthony Jablonski - Northwestern University MSA (Sports Analytics)
#
# Projects contract length and value for players expected to sign extensions,
# and tracks the extensions already signed before or during arbitration.
# Model rules: R/model.R   Data loading: R/data.R
# =============================================================================
suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(dplyr)
  library(DT)
  library(plotly)
  library(readxl)
})
# ---- Find the app folder -----------------------------------------------------
# Works however the app is started: runApp(), the Run App button, Source, or
# running lines in the console. R's working directory doesn't need to be set.
APP_DIR <- local({
  candidates <- c(
    getwd(),
    tryCatch(getSrcDirectory(function() NULL), error = function(e) ""),
    if (requireNamespace("rstudioapi", quietly = TRUE) && rstudioapi::isAvailable())
      tryCatch(dirname(rstudioapi::getSourceEditorContext()$path), error = function(e) ""),
    "C:/Users/User/Downloads/mlb_contract_app"
  )
  candidates <- candidates[nzchar(candidates)]
  found <- candidates[file.exists(file.path(candidates, "R", "model.R"))]
  if (!length(found)) stop(
    "Can't find the app folder (the one with R/model.R and data/). Run:\n",
    '  shiny::runApp("C:/Users/User/Downloads/mlb_contract_app")', call. = FALSE)
  normalizePath(found[1], winslash = "/")
})

source(file.path(APP_DIR, "R", "model.R"))
source(file.path(APP_DIR, "R", "data.R"))

TARGETS <- load_targets(file.path(APP_DIR, "data", "contract_value_with_model.xlsx"))
SIGNED  <- load_signed(file.path(APP_DIR, "data", "signings_before_or_during_arb.xlsx"))
A0      <- default_assumptions()

STATUS_COLORS <- c(
  "Pre-arb 1" = "#9cc3f0", "Pre-arb 2" = "#5d9de6", "Pre-arb 3" = "#2a78d6",
  "Arb 1" = "#f4a37f", "Arb 2" = "#ef8458", "Arb 3" = "#eb6834",
  "Free agent" = "#1baf7a"
)
money <- function(x, d = 1) ifelse(is.na(x), "-", paste0("$", formatC(x, format = "f", digits = d, big.mark = ","), "M"))

class_order <- c("Prospect", "Pre-arbitration", "Arbitration", "Free agent")
TARGETS$class <- mapply(player_class, TARGETS$service, TARGETS$team)
player_choices <- lapply(class_order, function(cl) {
  p <- sort(TARGETS$player[TARGETS$class == cl]); setNames(p, p)
})
names(player_choices) <- class_order
player_choices <- player_choices[lengths(player_choices) > 0]

# bslib 0.9+ warns that bg/inverse moved into navbar_options(); older versions
# don't have navbar_options(). Keep bg/inverse (works in both) and hide that warning.
quiet_navbar_warning <- function(expr) {
  withCallingHandlers(expr, warning = function(w) {
    if (grepl("navbar_options", conditionMessage(w))) invokeRestart("muffleWarning")
  })
}

# ---- UI ---------------------------------------------------------------------
assumption_inputs <- accordion(
  open = FALSE,
  accordion_panel(
    "Market", icon = icon("dollar-sign"),
    numericInput("dpw", "Open market $/WAR in 2027 ($M)", A0$dollars_per_war, min = 1, step = 0.5),
    numericInput("infl", "Salary inflation per year (%)", A0$inflation * 100, min = 0, step = 0.5),
    numericInput("disc", "Discount rate per year (%)", A0$discount * 100, min = 0, step = 0.5),
    numericInput("minsal", "Pre-arb salary ($M)", A0$min_salary, min = 0, step = 0.01),
    layout_columns(
      numericInput("arb1", "Arb 1 %", 25, min = 0, max = 100, step = 5),
      numericInput("arb2", "Arb 2 %", 40, min = 0, max = 100, step = 5),
      numericInput("arb3", "Arb 3 %", 60, min = 0, max = 100, step = 5)
    )
  ),
  accordion_panel(
    "Aging curve", icon = icon("chart-line"),
    numericInput("growth", "WAR gained per year under team control", A0$growth, step = 0.1),
    numericInput("decline", "WAR lost per year after decline age", A0$decline, step = 0.1),
    layout_columns(
      numericInput("dage", "Decline age, IF/OF", A0$decline_age, min = 20, max = 40),
      numericInput("dage_c", "Decline age, C", A0$decline_age_c, min = 20, max = 40)
    )
  ),
  accordion_panel(
    "Reset", icon = icon("rotate-left"),
    actionButton("reset", "Restore default assumptions", class = "btn-outline-secondary w-100")
  )
)

ui <- quiet_navbar_warning(page_navbar(
  title = "MLB Contract Extension Model",
  theme = bs_theme(version = 5, primary = "#2a78d6",
                   base_font = font_collection("system-ui", "-apple-system", "Segoe UI", "Roboto", "sans-serif")),
  bg = "#13294b", inverse = TRUE,
  fillable = FALSE,
  sidebar = sidebar(
    width = 320,
    selectizeInput("player", "Player", choices = player_choices,
                   selected = "Junior Caminero"),
    selectInput("opt_rule", "Club option years",
                c("Until WAR falls below 3.0" = "3.0", "Until WAR falls below 2.0" = "2.0",
                  "Until WAR falls below 1.0" = "1.0", "From my spreadsheet" = "sheet",
                  "None" = "none"), selected = "sheet"),
    assumption_inputs
  ),

  nav_panel(
    "Contract Projector", icon = icon("file-signature"),
    uiOutput("player_header"),
    uiOutput("value_boxes"),
    layout_columns(
      col_widths = c(7, 5),
      card(card_header("Projected WAR by season"), plotlyOutput("war_plot", height = "320px")),
      card(card_header("Market value vs. what the team would pay"), plotlyOutput("pay_plot", height = "320px"))
    ),
    card(card_header("Year-by-year valuation"), DTOutput("year_table", fill = FALSE)),
    card(card_header("How this was calculated"), uiOutput("explain"))
  ),

  nav_panel(
    "Contract Years", icon = icon("sliders"),
    layout_sidebar(
      sidebar = sidebar(
        title = "Contract length", width = 290,
        uiOutput("cy_player"),
        sliderInput("cy_years", "Number of contract years", min = 1, max = A0$horizon,
                    value = 8, step = 1, ticks = FALSE, sep = ""),
        actionButton("cy_reset", "Use the model's length", class = "btn-outline-primary w-100"),
        uiOutput("cy_note")
      ),
      tags$style(HTML(".cy-boxes .value-box-value { font-size: 1.6rem; white-space: nowrap; }
                       .cy-boxes .value-box-title { font-size: 0.85rem; }")),
      div(class = "cy-boxes", uiOutput("cy_boxes")),
      card(card_header("Value at every contract length"),
           p(class = "text-muted small mb-1",
             "Dark bar: the length you picked. Green outline: the model's length. Light gray: the final season projects below 1.0 WAR. Hover for details."),
           plotlyOutput("cy_curve", height = "320px")),
      card(card_header("Year-by-year valuation for the length you picked"),
           DTOutput("cy_table", fill = FALSE))
    )
  ),

  nav_panel(
    "All Projections", icon = icon("table-list"),
    card(
      card_header(
        class = "d-flex justify-content-between align-items-center",
        "Every target player under the current assumptions",
        downloadButton("dl_all", "Download CSV", class = "btn-sm btn-outline-primary")
      ),
      p(class = "text-muted small mb-2",
        "Projected value is Worth Today: the guaranteed years the team would otherwise pay for, in today's dollars. ",
        "Flat AAV spreads that cost evenly over the contract. Option years are valued separately and are not guaranteed."),
      DTOutput("all_table", fill = FALSE)
    ),
    card(card_header("Contract length vs. projected value"), plotlyOutput("all_plot", height = "420px"))
  ),

  nav_panel(
    "Signed Extensions", icon = icon("handshake"),
    card(
      card_header("Extensions signed before or during arbitration"),
      p(class = "text-muted small mb-2",
        "Remaining market value prices each projected season from 2027 at the current $/WAR and inflation. ",
        "Remaining owed assumes the deal's average annual value for each guaranteed year left; option salaries are not included. ",
        "Service at the start of the deal is estimated from current service time."),
      DTOutput("signed_table", fill = FALSE)
    ),
    card(card_header("Signed deals vs. your projection for the selected player"),
         plotlyOutput("signed_plot", height = "420px"))
  ),

  nav_panel(
    "Rule Check", icon = icon("list-check"),
    card(
      card_header("Where the model rules and your spreadsheet disagree"),
      p(class = "text-muted small mb-2",
        "Compares the rule engine with the projections, lengths and values in contract_value_with_model.xlsx at default assumptions. ",
        "Use it to decide whether to change the sheet or document an exception."),
      DTOutput("check_table", fill = FALSE)
    )
  ),

  nav_panel(
    "Methodology", icon = icon("book"),
    card(card_body(tags$div(class = "methodology", includeHTML(file.path(APP_DIR, "methodology.html")))))
  )
))

# ---- Server -----------------------------------------------------------------
# Year-by-year valuation table, used by the Contract Projector and Contract Years tabs.
year_table_dt <- function(tbl) {
  g <- tbl[tbl$Type == "Guaranteed", ]
  total <- data.frame(Year = NA, Season = NA, Age = NA, Status = "Total (guaranteed)", Type = "",
                      WAR = round(sum(g$WAR), 1), DollarsPerWAR = NA,
                      MarketValue = round(sum(g$MarketValue), 2), TeamPays = round(sum(g$TeamPays), 2),
                      DiscountFactor = round(sum(g$DiscountFactor), 3), WorthToday = round(sum(g$WorthToday), 2))
  out <- rbind(tbl, total)
  names(out) <- c("Year", "Season", "Age", "Status", "Type", "WAR", "$/WAR ($M)",
                  "Market value ($M)", "Team pays ($M)", "Discount factor", "Worth today ($M)")
  datatable(out, rownames = FALSE, options = list(dom = "t", pageLength = 20, ordering = FALSE),
            class = "compact stripe") %>%
    formatRound("WAR", 1) %>%
    formatRound(c("$/WAR ($M)", "Market value ($M)", "Team pays ($M)", "Worth today ($M)"), 2) %>%
    formatRound("Discount factor", 3) %>%
    formatStyle("Type", target = "row", color = styleEqual("Club option", "#898781")) %>%
    formatStyle("Status", target = "row", fontWeight = styleEqual("Total (guaranteed)", "bold"))
}

server <- function(input, output, session) {

  observeEvent(input$reset, {
    updateNumericInput(session, "dpw", value = A0$dollars_per_war)
    updateNumericInput(session, "infl", value = A0$inflation * 100)
    updateNumericInput(session, "disc", value = A0$discount * 100)
    updateNumericInput(session, "minsal", value = A0$min_salary)
    updateNumericInput(session, "arb1", value = 25)
    updateNumericInput(session, "arb2", value = 40)
    updateNumericInput(session, "arb3", value = 60)
    updateNumericInput(session, "growth", value = A0$growth)
    updateNumericInput(session, "decline", value = A0$decline)
    updateNumericInput(session, "dage", value = A0$decline_age)
    updateNumericInput(session, "dage_c", value = A0$decline_age_c)
  })

  assumptions <- reactive({
    v <- function(x, d) if (is.null(x) || is.na(x)) d else x
    a <- A0
    a$dollars_per_war <- v(input$dpw, A0$dollars_per_war)
    a$inflation <- v(input$infl, 3) / 100
    a$discount  <- v(input$disc, 8) / 100
    a$min_salary <- v(input$minsal, A0$min_salary)
    a$arb_pct <- c(v(input$arb1, 25), v(input$arb2, 40), v(input$arb3, 60)) / 100
    a$growth  <- v(input$growth, A0$growth)
    a$decline <- v(input$decline, A0$decline)
    a$decline_age   <- v(input$dage, A0$decline_age)
    a$decline_age_c <- v(input$dage_c, A0$decline_age_c)
    a
  })

  # WAR comes from the model rules. Contract length is the rule's length, which is
  # the most the rules allow (prospects with no service: up to 8 years); when the
  # spreadsheet chose fewer years within that limit, the spreadsheet's choice is used.
  run_player <- function(p, a, opt_rule) {
    rule <- value_player(p, a)
    years <- if (!is.na(p$sheet_years) && p$sheet_years < rule$years) p$sheet_years else rule$years
    block <- CLUB_OPTION_BLOCKS[[p$player]]
    opts <- if (opt_rule == "sheet") {
      if (!is.null(block)) as.integer(block - a$first_season + 1L)
      else parse_option_years(p$sheet_options, a$first_season)
    } else NULL
    r <- value_player(p, a,
                      option_rule = if (opt_rule == "sheet") "none" else opt_rule,
                      years_override = years, options_override = opts)
    r$rule_years <- rule$years
    r$chose_fewer <- years < rule$years
    r
  }

  selected <- reactive({
    req(input$player)
    TARGETS[TARGETS$player == input$player, ][1, ]
  })

  result <- reactive(run_player(selected(), assumptions(), input$opt_rule))

  # -- Contract Projector -----------------------------------------------------
  output$player_header <- renderUI({
    p <- selected(); r <- result()
    div(class = "d-flex flex-wrap align-items-baseline gap-3 mb-2",
        h3(class = "mb-0", p$player),
        span(class = "text-muted",
             sprintf("%s | %s | Age %d in 2027 | %.3f years of service | %s | Next contract starts in %s",
                     p$team, p$position, as.integer(p$age), p$service, r$class, r$start_status)))
  })

  output$value_boxes <- renderUI({
    r <- result()
    seasons <- if (r$years > 0) sprintf("%d-%d", A0$first_season, A0$first_season + r$years - 1) else "None"
    block <- CLUB_OPTION_BLOCKS[[selected()$player]]
    opt_txt <- if (!is.null(block) && length(r$option_seasons) == length(block) && input$opt_rule == "sheet") {
      sprintf("%d club option: %d more years (%d-%d)", block[1], length(block), block[1], max(block))
    } else if (length(r$option_seasons)) {
      s <- range(r$option_seasons)
      paste0("Club option", if (diff(s) > 0) "s " else " ",
             if (diff(s) > 0) paste0(s[1], "-", s[2]) else s[1])
    } else "No club options"
    layout_columns(
      fill = FALSE,
      value_box(title = "Contract length", value = if (r$years > 0) paste(r$years, "years") else "No extension",
                p(seasons, " | ", r$method), p(opt_txt),
                theme = "primary"),
      value_box(title = "Projected value (Worth Today)", value = money(r$worth_today),
                p("Guaranteed years, in today's dollars"),
                if (length(r$option_seasons))
                  p(sprintf("With club options exercised: %s", money(r$worth_today + r$option_worth))),
                theme = "success"),
      value_box(title = "Total market value", value = money(r$total_market),
                p("Sum of yearly market values, not discounted"),
                theme = "light"),
      value_box(title = "Flat salary equivalent", value = paste0(money(r$flat_aav), " / yr"),
                p(sprintf("%s over %d years at the same present cost", money(r$flat_total), r$years)),
                theme = "light")
    )
  })

  output$war_plot <- renderPlotly({
    r <- result(); tbl <- r$table; req(!is.null(tbl))
    tbl$Status <- factor(tbl$Status, levels = STATUS_LEVELS)
    tbl$alpha  <- ifelse(tbl$Type == "Club option", 0.45, 1)
    tbl$label  <- sprintf("%d (age %d)<br>%s%s<br>WAR %.1f", tbl$Season, tbl$Age, tbl$Status,
                          ifelse(tbl$Type == "Club option", " - club option", ""), tbl$WAR)
    plt <- plot_ly()
    for (s in levels(droplevels(tbl$Status))) {
      d <- tbl[tbl$Status == s, ]
      plt <- add_bars(plt, data = d, x = ~Season, y = ~WAR, name = s,
                      marker = list(color = STATUS_COLORS[[s]], opacity = d$alpha),
                      text = ~label, hoverinfo = "text", textposition = "none")
    }
    base <- r$war[1]
    plt %>% layout(
      barmode = "overlay", bargap = 0.25,
      xaxis = list(title = "", dtick = 1, tickangle = -45),
      yaxis = list(title = "Projected WAR", zeroline = TRUE),
      shapes = list(
        list(type = "line", xref = "paper", x0 = 0, x1 = 1, y0 = base, y1 = base,
             line = list(color = "#898781", dash = "dot", width = 1)),
        list(type = "line", xref = "paper", x0 = 0, x1 = 1, y0 = 1, y1 = 1,
             line = list(color = "#d03b3b", dash = "dash", width = 1))),
      annotations = list(
        list(xref = "paper", x = 1, y = base, text = "2027 projection", showarrow = FALSE,
             xanchor = "right", yanchor = "bottom", bgcolor = "rgba(255,255,255,0.85)",
             font = list(size = 10, color = "#52514e")),
        list(xref = "paper", x = 1, y = 1, text = "1.0 WAR", showarrow = FALSE,
             xanchor = "right", yanchor = "bottom", bgcolor = "rgba(255,255,255,0.85)",
             font = list(size = 10, color = "#d03b3b"))),
      legend = list(orientation = "h", y = -0.3)
    ) %>% config(displayModeBar = FALSE)
  })

  output$pay_plot <- renderPlotly({
    tbl <- result()$table; req(!is.null(tbl))
    tbl <- tbl[tbl$Type == "Guaranteed", ]
    plot_ly(tbl, x = ~Season) %>%
      add_bars(y = ~MarketValue, name = "Market value", marker = list(color = "#c3c2b7"),
               hovertemplate = "%{x}: $%{y:.1f}M market value<extra></extra>") %>%
      add_bars(y = ~TeamPays, name = "Team pays without extension", marker = list(color = "#2a78d6"),
               hovertemplate = "%{x}: $%{y:.1f}M team pays<extra></extra>") %>%
      layout(barmode = "group", xaxis = list(title = "", dtick = 1, tickangle = -45),
             yaxis = list(title = "$ millions"), legend = list(orientation = "h", y = -0.3)) %>%
      config(displayModeBar = FALSE)
  })

  output$year_table <- renderDT({
    tbl <- result()$table; req(!is.null(tbl))
    year_table_dt(tbl)
  })

  output$explain <- renderUI({
    p <- selected(); r <- result(); a <- assumptions()
    w <- r$war[1:3]
    method_txt <- if (r$method == "Mountain") {
      sprintf("2027-2029 WAR (%.1f, %.1f, %.1f) never decreases, so the mountain method keeps every season with WAR at or above the 2027 projection of %.1f.",
              w[1], w[2], w[3], w[1])
    } else {
      sprintf("2027-2029 WAR (%.1f, %.1f, %.1f) decreases, so the contract runs until projected WAR falls below 1.0.",
              w[1], w[2], w[3])
    }
    notes <- c(
      if (!is.null(CLUB_OPTION_BLOCKS[[p$player]]) && input$opt_rule == "sheet") {
        b <- CLUB_OPTION_BLOCKS[[p$player]]
        sprintf("Club option: %d guaranteed years, then a %d club option that, if exercised, signs him for %d more seasons (%d-%d).",
                r$years, b[1], length(b), b[1], max(b))
      },
      if (isTRUE(r$chose_fewer))
        sprintf("Your spreadsheet chose %d years; the rule allows up to %d.", r$years, r$rule_years),
      if (r$years == 0) "Projected WAR starts below 1.0, so the model does not recommend an extension."
    )
    sheet_cmp <- if (!is.na(p$sheet_worth_today)) {
      with_opts <- !is.null(CLUB_OPTION_BLOCKS[[p$player]]) && p$sheet_years > r$years
      app_val <- if (with_opts) r$worth_today + r$option_worth else r$worth_today
      diff <- app_val - p$sheet_worth_today
      sprintf("Your spreadsheet: %s over %d years%s. Difference: %s.",
              money(p$sheet_worth_today, 2), as.integer(p$sheet_years),
              if (with_opts) " (guaranteed years plus the club option)" else "",
              if (abs(diff) < 0.05) "matches" else money(diff, 2))
    } else "No spreadsheet value for this player."
    tagList(
      tags$p(method_txt),
      if (length(notes)) tags$ul(lapply(notes, tags$li)),
      tags$p(tags$strong("Market value each year: "),
             sprintf("WAR x $%.2fM x %.2f^(year - 1).", a$dollars_per_war, 1 + a$inflation)),
      tags$p(tags$strong("Worth Today: "), tags$code(r$formula)),
      tags$p(class = "text-muted", sheet_cmp)
    )
  })

  # -- All Projections --------------------------------------------------------
  all_results <- reactive({
    a <- assumptions(); opt <- input$opt_rule
    bind_rows(lapply(seq_len(nrow(TARGETS)), function(i) {
      p <- TARGETS[i, ]; r <- run_player(p, a, opt)
      tibble(
        Player = p$player, Team = p$team, Pos = p$position, Age = as.integer(p$age),
        Service = p$service, Class = r$class, `Starts in` = r$start_status,
        `2027 WAR` = p$war_2027, Method = r$method, Years = r$years,
        Seasons = if (r$years > 0) sprintf("%d-%d", 2027, 2026 + r$years) else "-",
        `Club options` = if (length(r$option_seasons)) paste(range(r$option_seasons), collapse = "-") else "-",
        `Total market value` = r$total_market, `Worth today` = r$worth_today,
        `Flat AAV` = r$flat_aav, `Worth today with options` = round(r$worth_today + r$option_worth, 2),
        `Sheet years` = p$sheet_years, `Sheet worth today` = p$sheet_worth_today
      )
    }))
  })

  output$all_table <- renderDT({
    d <- all_results()
    datatable(d, rownames = FALSE, class = "compact stripe",
              options = list(pageLength = 25, scrollX = TRUE, order = list(list(13, "desc")))) %>%
      formatRound("2027 WAR", 1) %>%
      formatRound(c("Total market value", "Worth today", "Flat AAV", "Worth today with options", "Sheet worth today"), 2) %>%
      formatRound("Service", 3)
  })

  output$dl_all <- downloadHandler(
    filename = function() paste0("contract_projections_", Sys.Date(), ".csv"),
    content = function(file) write.csv(all_results(), file, row.names = FALSE)
  )

  output$all_plot <- renderPlotly({
    d <- all_results() %>% filter(Years > 0)
    d$Class <- factor(d$Class, levels = class_order)
    cols <- c("Prospect" = "#9cc3f0", "Pre-arbitration" = "#2a78d6",
              "Arbitration" = "#eb6834", "Free agent" = "#1baf7a")
    plot_ly(d, x = ~Years, y = ~`Worth today`, color = ~Class, colors = cols,
            type = "scatter", mode = "markers", marker = list(size = 10, line = list(color = "#fff", width = 1)),
            text = ~sprintf("%s (%s)<br>%d years, %s<br>Flat AAV %s", Player, Team, Years,
                            money(`Worth today`), money(`Flat AAV`)),
            hoverinfo = "text") %>%
      layout(xaxis = list(title = "Contract length (years)", dtick = 1),
             yaxis = list(title = "Worth today ($M)"), legend = list(orientation = "h", y = -0.2)) %>%
      config(displayModeBar = FALSE)
  })

  # -- Signed Extensions ------------------------------------------------------
  signed_values <- reactive({
    a <- assumptions()
    SIGNED %>% rowwise() %>% mutate(
      seasons_valued = length(war_remaining),
      rem_war = round(sum(war_remaining), 1),
      rem_market = round(sum(war_remaining * a$dollars_per_war *
                               (1 + a$inflation)^(seq_along(war_remaining) - 1)), 1),
      rem_owed = round(aav * years_left, 1),
      surplus = round(rem_market - rem_owed, 1)
    ) %>% ungroup()
  })

  output$signed_table <- renderDT({
    d <- signed_values() %>% transmute(
      Player = player, Team = team, Pos = position, `Age 2027` = as.integer(age),
      `First year` = as.integer(first_year), Years = as.integer(years), `Value ($M)` = value,
      `AAV ($M)` = aav, `Extension type` = stage, `Deal starts in` = start_status,
      `Club options` = ifelse(is.na(club_options), "-", club_options),
      `Guaranteed years left` = as.integer(years_left), `Projected WAR left` = rem_war,
      `Remaining market value ($M)` = rem_market, `Remaining owed ($M)` = rem_owed,
      `Surplus ($M)` = surplus
    )
    datatable(d, rownames = FALSE, class = "compact stripe",
              options = list(pageLength = 25, scrollX = TRUE, order = list(list(15, "desc")))) %>%
      formatStyle("Surplus ($M)", color = styleInterval(0, c("#d03b3b", "#0c7a0c")), fontWeight = "bold")
  })

  output$signed_plot <- renderPlotly({
    d <- signed_values()
    r <- result(); p <- selected()
    cols <- c("Pre-arbitration extension" = "#2a78d6", "Arbitration extension" = "#eb6834",
              "Veteran free-agent extension" = "#1baf7a")
    d$stage <- factor(d$stage, levels = names(cols))
    plt <- plot_ly(d, x = ~years, y = ~aav, color = ~stage, colors = cols,
                   type = "scatter", mode = "markers",
                   marker = list(size = 9, opacity = 0.75, line = list(color = "#fff", width = 1)),
                   text = ~sprintf("%s (%s, %d)<br>%d yrs / $%.1fM<br>AAV $%.1fM<br>%s",
                                   player, team, as.integer(first_year), as.integer(years), value, aav, stage),
                   hoverinfo = "text")
    if (r$years > 0) {
      plt <- plt %>% add_trace(
        x = r$years, y = r$flat_aav, type = "scatter", mode = "markers+text", inherit = FALSE,
        name = paste(p$player, "(model)"),
        marker = list(size = 16, symbol = "star", color = "#13294b"),
        text = p$player, textposition = "top center",
        hovertext = sprintf("%s model projection<br>%d yrs, flat AAV %s<br>Worth today %s",
                            p$player, r$years, money(r$flat_aav), money(r$worth_today)),
        hoverinfo = "text")
    }
    plt %>% layout(xaxis = list(title = "Contract length (years)", dtick = 1),
                   yaxis = list(title = "Average annual value ($M)"),
                   legend = list(orientation = "h", y = -0.2)) %>%
      config(displayModeBar = FALSE)
  })

  # -- Rule Check -------------------------------------------------------------
  output$check_table <- renderDT({
    rows <- lapply(seq_len(nrow(TARGETS)), function(i) {
      p <- TARGETS[i, ]
      if (p$source != "Modeled in spreadsheet") return(NULL)
      m <- value_player(p, A0)
      s <- value_player(p, A0, war_override = p$sheet_war[[1]], years_override = p$sheet_years)
      block <- CLUB_OPTION_BLOCKS[[p$player]]
      sw <- p$sheet_war[[1]]; sw <- sw[!is.na(sw)]
      mw <- m$war[seq_along(sw)]
      issues <- c(
        if (!isTRUE(all.equal(sw, mw, tolerance = 1e-6)))
          sprintf("WAR path differs. Sheet: %s. Rules: %s.", paste(sw, collapse = ", "), paste(mw, collapse = ", ")),
        if (!is.na(p$sheet_years) && p$sheet_years > m$years + length(block))
          sprintf("Length is longer than the rules allow: sheet %d years, rules up to %d (%s).",
                  as.integer(p$sheet_years), m$years, m$class),
        if (!is.na(p$sheet_worth_today) && abs(s$worth_today - p$sheet_worth_today) > 0.05)
          sprintf("Worth Today differs using your own WAR and length: sheet %s, model %s. The sheet formula uses a different service bucket (%.3f years = %s).",
                  money(p$sheet_worth_today, 2), money(s$worth_today, 2), p$service, s$start_status)
      )
      if (!length(issues)) return(NULL)
      tibble(Player = p$player, Service = p$service, Age = as.integer(p$age), Pos = p$position,
             Issue = paste(issues, collapse = " "))
    })
    d <- bind_rows(rows)
    if (nrow(d) == 0) {
      d <- tibble(Player = "None", Service = NA_real_, Age = NA_integer_, Pos = "",
                  Issue = "Your spreadsheet and the model rules agree for every player.")
    }
    datatable(d, rownames = FALSE, class = "compact stripe",
              options = list(dom = "t", pageLength = 50)) %>%
      formatRound("Service", 3)
  })

  # -- Contract Years ---------------------------------------------------------
  # The slider starts at the model's length for the selected player and resets
  # to it when the player changes or the reset button is clicked.
  observeEvent(selected(), {
    updateSliderInput(session, "cy_years", value = max(1, isolate(result()$years)))
  })
  observeEvent(input$cy_reset, {
    updateSliderInput(session, "cy_years", value = max(1, result()$years))
  })

  cy_result <- reactive({
    req(input$cy_years)
    value_player(selected(), assumptions(), years_override = input$cy_years)
  })

  cy_curve_data <- reactive({
    p <- selected(); a <- assumptions()
    bind_rows(lapply(seq_len(a$horizon), function(n) {
      r <- value_player(p, a, years_override = n)
      tibble(Years = n, Last = a$first_season + n - 1, LastWAR = r$war[n],
             Worth = r$worth_today, AAV = r$flat_aav, Market = r$total_market)
    }))
  })

  output$cy_player <- renderUI({
    p <- selected()
    tags$p(class = "mb-2",
           tags$strong(p$player), tags$br(),
           tags$span(class = "text-muted small",
                     sprintf("%s | %s | age %d in 2027. Change the player in the left sidebar.",
                             p$team, p$position, as.integer(p$age))))
  })

  output$cy_note <- renderUI({
    n <- input$cy_years; req(n)
    r <- result(); cr <- cy_result(); p <- selected(); a <- assumptions()
    last_war <- cr$war[n]
    msgs <- c(
      if (n == r$years) sprintf("This is the model's length (%s).", r$method),
      if (n > r$years) sprintf("%d %s longer than the model's %d. WAR in %d is projected at %.1f.",
                               n - r$years, if (n - r$years == 1) "year" else "years",
                               r$years, a$first_season + n - 1, last_war),
      if (n < r$years) sprintf("%d %s shorter than the model's %d.", r$years - n,
                               if (r$years - n == 1) "year" else "years", r$years),
      if (last_war < 1) "The final season projects below 1.0 WAR."
    )
    tags$div(class = "small mt-3", lapply(msgs, tags$p, class = "mb-1"))
  })

  output$cy_boxes <- renderUI({
    n <- input$cy_years; req(n)
    cr <- cy_result(); r <- result()
    diff <- cr$worth_today - r$worth_today
    layout_columns(
      fill = FALSE,
      value_box(title = "Contract", value = paste(n, if (n == 1) "year" else "years"),
                p(sprintf("%d-%d", A0$first_season, A0$first_season + n - 1)), theme = "primary"),
      value_box(title = "Projected value (Worth Today)", value = money(cr$worth_today),
                p("Guaranteed years, in today's dollars"), theme = "success"),
      value_box(title = "Flat salary equivalent", value = money(cr$flat_aav),
                p(sprintf("per year, %s total", money(cr$flat_total))), theme = "light"),
      value_box(title = sprintf("vs. model's %d years", r$years),
                value = if (abs(diff) < 0.05) "Same" else paste0(if (diff > 0) "+" else "-", money(abs(diff))),
                p(sprintf("Model: %s", money(r$worth_today))), theme = "light")
    )
  })

  output$cy_curve <- renderPlotly({
    d <- cy_curve_data(); n <- input$cy_years; m <- result()$years; req(n)
    d$fill <- ifelse(d$Years == n, "#13294b", ifelse(d$LastWAR < 1, "#e3e1da", "#9cc3f0"))
    d$line <- ifelse(d$Years == m, "#1baf7a", "rgba(0,0,0,0)")
    plot_ly(d, x = ~Years, y = ~Worth, type = "bar",
            marker = list(color = d$fill, line = list(color = d$line, width = 3)),
            text = ~sprintf("%d years (through %d)<br>Worth today %s<br>Flat AAV %s<br>Final-season WAR %.1f",
                            Years, Last, money(Worth), money(AAV), LastWAR),
            hoverinfo = "text", textposition = "none") %>%
      layout(xaxis = list(title = "Contract years", dtick = 1),
             yaxis = list(title = "Worth today ($M)"), bargap = 0.2) %>%
      config(displayModeBar = FALSE)
  })

  output$cy_table <- renderDT({
    tbl <- cy_result()$table; req(!is.null(tbl))
    year_table_dt(tbl)
  })
}

shinyApp(ui, server)
