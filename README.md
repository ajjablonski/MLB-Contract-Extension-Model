# Projecting Contract Value for Unproven MLB Players

**Should a team sign a young player to an extension now, and for how much?**

This project builds a transparent, rule-based model that projects contract length
and contract value for MLB position players who are candidates for extensions
before or during arbitration. It is delivered as an interactive R Shiny app.

**Live app:** https://ajjablonski.shinyapps.io/mlb-contract-model/

![Contract Projector tab: Junior Caminero's projected contract](docs/contract_projector.png)

**Author:** Anthony Jablonski, Northwestern University MSA '26 (Sports Analytics)

---

## The question

A player under team control is cheap for his first six seasons. He earns about the
league minimum for three pre-arbitration years, then a rising share of his market
value through three arbitration years. After that he becomes a free agent and
costs full market price.

An extension trades that path for guaranteed money now. The team takes on risk;
in exchange it can buy free-agent seasons at a discount. The model asks one
question for each player:

> **What would it cost to keep this player, season by season, without an extension?**

That cost, in today's dollars, is the most a team should guarantee. A deal below
it saves the team money; a deal above it does not. A front office can use the
number as a ceiling to negotiate against.

## Player selection

The model covers **position players** (no pitchers) whose skills suggest their
production will hold up. A player qualifies in one of two ways:

| Path | Requirement |
|---|---|
| **1. Contact** | Strikeout rate (K%) **at or below 22.0%**. This qualifies a player on its own. |
| **2. Production** | If K% is above 22.0%: batting average (AVG) **at or above .250**, **and** either on-base percentage (OBP) **at or above .340** or slugging percentage (SLG) **at or above .450**. |

**Why these filters.** K% stabilizes faster than most hitting statistics, and a
low strikeout rate is one of the clearest signs that a young hitter's contact
skills will carry from the minors to the majors and hold up with age, so it is
enough by itself. A hitter who strikes out more can still qualify, but only if he
makes enough contact to hit .250 and adds value another way: by reaching base
(OBP) or hitting for power (SLG). That keeps productive on-base and power bats
in the pool while screening out high-strikeout hitters who do neither.

## Data

| Dataset | Players | Contents |
|---|---|---|
| `contract_value_with_model.xlsx` | 55 | Players projected to sign extensions (plus a few free agents): age, team, position, service time, 2027-2040 WAR projections, contract length, club options, market value and Worth Today |
| `signings_before_or_during_arb.xlsx` | 55 | Extensions already signed, from pre-arbitration through the final arbitration year: length, total value, first season, options, service time, WAR projections for the remaining seasons |

The 55 target players span 8 prospects with no MLB service, 21 pre-arbitration
players, 17 arbitration players and 9 free agents.

The 55 signed deals fall into three extension types, based on which years each
deal buys:

| Extension type | What the deal buys | Deals | Examples |
|---|---|---|---|
| **Pre-arbitration extension** | Pre-arbitration, arbitration and free-agent years | 32 | Ronald Acuña Jr., Corbin Carroll, Jackson Chourio |
| **Arbitration extension** | Remaining arbitration years plus free-agent years | 20 | Rafael Devers, Matt Olson, Cal Raleigh |
| **Veteran free-agent extension** | Free-agent years only: signed during the final arbitration year, starting the next season | 3 | Mookie Betts, Francisco Lindor, Vladimir Guerrero Jr. |

**Sources:** 2027 WAR projections from FanGraphs Depth Charts; contracts and
service time from Spotrac and Baseball Reference.

## Methodology

### 1. Where the new contract starts

Service time sets the first season of the new deal. Each later season moves one
step along the path.

| Years of MLB service | Contract starts in | Team pays |
|---|---|---|
| 0-1 | Pre-arbitration year 1 | $0.78M |
| 1-2 | Pre-arbitration year 2 | $0.78M |
| 2-3 | Pre-arbitration year 3 | $0.78M |
| 3-4 | Arbitration year 1 | 25% of market value |
| 4-5 | Arbitration year 2 | 40% of market value |
| 5-6 | Arbitration year 3 | 60% of market value |
| 6+ (or currently a free agent) | Free agency | 100% of market value |

### 2. WAR projections

Every projection starts from the player's **2027 FanGraphs Depth Charts WAR**.
Each later season follows an aging rule:

- **Under team control and younger than the decline age:** +0.3 WAR per year
- **Would be a free agent and younger than the decline age:** flat
- **At or past the decline age:** -0.5 WAR per year

The decline age is **30 for infielders and outfielders** and **28 for catchers**,
since catchers decline earlier.

*Example:* a shortstop aged 23 in 2027 with one year of service, projected at
2.3 WAR, would project as 2.3, 2.6, 2.9, 3.2, 3.5, 3.5, 3.5, 3.0, 2.5.

### 3. Contract length

- **Mountain method:** if 2027-2029 WAR never decreases, the contract keeps every
  season whose WAR is at least the 2027 projection.
- **Decline method:** if 2027-2029 WAR decreases at any point, the contract runs
  until projected WAR falls below 1.0.

Contracts can run up to 14 years (2027-2040). The model gives the longest length
the rules allow; I can choose fewer years for an individual player.

**Historical guide for early-career players.** Past extensions show a clear
ceiling on how long teams commit to players who have not yet proven themselves
in the majors, and I use it when choosing contract lengths for prospects and
rookies:

| When the player signed | Longest deal so far | Examples |
|---|---|---|
| **Prospect** (no MLB service, before his debut) | **8 years** | Jackson Chourio (8 yrs, $82M, 2023), Colt Emerson (8 yrs, $95M, 2026), Cooper Pratt (8 yrs, $50.75M, 2026) |
| **Unproven rookie** (a few days to weeks of MLB service) | **9 years** | Konnor Griffin (9 yrs, $140M, 2026) |

Konnor Griffin is the latest example of an unproven rookie signing the longest
term: the Pirates gave him nine years after only five days of MLB service.

The exception is Julio Rodríguez, who signed 12 guaranteed years during his 2022
rookie season. He signed only after four months as an All-Star-level starter,
though, so he was no longer an unproven player.

*Sources:* [Earliest contract extensions in MLB history](https://www.mlb.com/news/earliest-contract-extensions-in-mlb-history/c-269677352) (MLB.com);
[Mariners sign star rookie Julio Rodríguez to long-term contract extension](https://www.cbssports.com/mlb/news/mariners-close-to-signing-star-rookie-julio-rodriguez-to-14-year-contract-extension-per-reports) (CBS Sports).

### 4. Club options

Club option years can follow the guaranteed contract, either chosen player by
player or added while projected WAR stays above 3.0, 2.0 or 1.0. Option years are
valued separately from the guaranteed money.

*Example:* **Junior Caminero** gets 8 guaranteed years (mountain method,
2027-2034), then a 2035 club option that signs him for 6 more seasons
(2035-2040), similar to the structure of Julio Rodríguez's extension.

### 5. Valuation

Open-market value starts at **$8.5M per WAR** in 2027 and grows **3% per year**
for salary inflation. Future payments are discounted **8% per year**; the first
season is never discounted.

```
Market value (year t) = WAR(t) x 8.5 x 1.03^(t - 1)
Total market value    = sum of market values over the contract
Worth Today           = sum of  Team pays(t) / 1.08^(t - 1)
Flat salary (AAV)     = Worth Today / sum of 1 / 1.08^(t - 1)
```

**Worth Today** is the model's projected contract value: what the team would pay
for those seasons without an extension, in today's dollars. The **flat salary**
spreads that same cost evenly across the contract, the way extensions are usually
quoted.

*Example:* a player with two years of service signing a deal would be valued as
`0.78 + (MV2 x 0.25)/1.08 + (MV3 x 0.40)/1.08^2 + (MV4 x 0.60)/1.08^3 + MV5/1.08^4 + ...`

### Key assumptions

| Assumption | Value | Why |
|---|---|---|
| $/WAR | $8.5M | In line with public estimates of the free-agent price of a win |
| Salary inflation | 3% per year | Long-run growth in MLB salaries |
| Discount rate | 8% per year | Money paid later costs the team less; public analysts use 5-10% |
| Arbitration shares | 25% / 40% / 60% | Common rule of thumb for arbitration salaries relative to market value |
| Pre-arb salary | $0.78M | Approximately the MLB minimum |

Every assumption can be changed in the app's sidebar to test how sensitive the
results are.

## Results

Projected values for the top candidates at default assumptions:

| Player | Team | Pos | Years | Method | Worth Today | With club options |
|---|---|---|---|---|---|---|
| Junior Caminero | TB | 3B | 8 + 6-yr option | Mountain | $242.4M | $389.2M |
| Elly De La Cruz | CIN | SS | 6 | Mountain | $193.6M | $228.1M |
| Gabriel Moreno | ARI | C | 9 | Decline | $172.3M | - |
| William Contreras | MIL | C | 8 | Decline | $151.2M | - |
| James Wood | WSH | LF | 7 | Mountain | $149.8M | $214.7M |
| Cole Young | SEA | 2B | 9 | Mountain | $137.3M | $165.0M |
| Luke Keaschall | MIN | 2B | 8 | Mountain | $126.0M | $145.2M |
| Jac Caglianone | KC | RF | 8 | Mountain | $123.2M | $141.8M |

**What the model shows**

- **Free-agent years drive the value of an extension.** Pre-arbitration seasons cost
  the team almost nothing, so most of an extension's cost comes from the
  free-agent seasons it buys out.
- **Earlier extensions create more team value.** A player signed in his first
  pre-arbitration year gives the team six cheap seasons before any free-agent
  years. A veteran in his final arbitration year, such as Steven Kwan (4 years,
  $59.2M Worth Today), is priced close to the open market.
- **Catchers decline earlier**, so their contracts run shorter for the same 2027
  projection.

## The app

| Tab | What it does |
|---|---|
| **Contract Projector** | One player's contract length, Worth Today, total market value and flat salary, with a WAR chart by contract status, a year-by-year table and the formula written out |
| **Contract Years** | Slide a player's contract from 1 to 14 years and see how its value changes, compared with the model's length |
| **All Projections** | Every target player under the current assumptions; download as CSV |
| **Signed Extensions** | Deals already signed, labeled by extension type: market value of the remaining seasons against what is still owed, and where a selected player's projection falls among them |
| **Rule Check** | Every place the spreadsheet and the model rules disagree |
| **Methodology** | The full set of rules |

## Limitations and next steps

- **Projections are rule-based.** Every player follows the same aging curve from
  a single 2027 projection, so the model shows one expected path, not a range of
  outcomes.
- **No bust or star scenarios yet.** The next step is a model that uses K%, OBP,
  age, level and position to estimate each player's chances of becoming a star,
  a regular or a bust, and weights the valuation by those outcomes.
- **Backtesting.** Running the model on past extensions (for example Ronald
  Acuña Jr., Ozzie Albies, Fernando Tatis Jr. and Corbin Carroll) with only the
  information available at signing would test how well it prices real deals.
- **Simplified contract rules.** Super Two status, signing bonuses, escalators
  and back-loaded salaries are not modeled, and service time at signing for
  past deals is estimated.
- **Market inputs are assumptions.** $/WAR, inflation, the discount rate and
  arbitration shares are reasonable public estimates, not team data.

## Repository structure

```
app.R              Shiny interface: sidebar and tabs
R/model.R          Model rules: service time, WAR projections, contract length, valuation
R/data.R           Reads the two spreadsheets
data/              contract_value_with_model.xlsx, signings_before_or_during_arb.xlsx
methodology.md     Methodology text (methodology.html is the version the app displays)
docs/              Screenshot used in this README
```

## Run it locally

```r
install.packages(c("shiny", "bslib", "dplyr", "DT", "plotly", "readxl"))
shiny::runApp("path/to/this/folder")
```

## Author

Anthony Jablonski, Northwestern University MSA '26 (Sports Analytics)
