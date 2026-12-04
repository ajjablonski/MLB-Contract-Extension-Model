### What the model answers

For a player a team may extend, the model asks: **what would it cost to keep him without an extension?** That cost, in today's dollars, is the most a team should guarantee. A deal below it saves the team money; a deal above it does not.

### 1. Where the contract starts

Service time sets the first season of the new deal:

| Years of MLB service | Contract starts in |
|---|---|
| 0-1 | Pre-arbitration year 1 |
| 1-2 | Pre-arbitration year 2 |
| 2-3 | Pre-arbitration year 3 |
| 3-4 | Arbitration year 1 |
| 4-5 | Arbitration year 2 |
| 5-6 | Arbitration year 3 |
| 6+ (or currently a free agent) | Free agency |

Each later season moves one step along that path.

### 2. WAR projections

- **2027:** FanGraphs Depth Charts projection.
- **Each later season:**
  - At or past the decline age (**30** for infielders and outfielders, **28** for catchers): **-0.5 WAR** per year.
  - Before the decline age, while still pre-arb or in arbitration: **+0.3 WAR** per year.
  - Before the decline age, in a season that would be free agency: **flat**.

### 3. Contract length

- **Mountain method:** if 2027-2029 WAR never decreases, keep every season whose WAR is at least the 2027 projection.
- **Decline method:** if 2027-2029 WAR decreases at any point, keep seasons until WAR falls below 1.0.
- **No caps:** any player's contract can run up to 14 years (2027-2040). The rule gives the most years allowed; the spreadsheet can choose fewer.
- **Club options** follow the guaranteed years, either from the spreadsheet or until WAR falls below a chosen level (3.0, 2.0 or 1.0). Option years are valued separately from the guaranteed contract.
- **Junior Caminero:** 8 guaranteed years (mountain method, 2027-2034), then a 2035 club option that, if exercised, signs him for 6 more seasons (2035-2040), ending as his WAR approaches 3.0. This mirrors Julio Rodriguez's deal, where a club option extends the contract beyond its guaranteed years.

### 4. Market value

Open-market value starts at **$8.5M per WAR** in 2027 and grows **3% per year**:

> Market value in year *t* = WAR*t* x 8.5 x 1.03^(*t* - 1)

**Total market value** adds these up for the guaranteed years.

### 5. What the team would pay (Worth Today)

| Status | Team pays |
|---|---|
| Pre-arbitration | $0.78M |
| Arbitration 1 / 2 / 3 | 25% / 40% / 60% of market value |
| Free agency | 100% of market value |

Each payment is discounted **8% per year**. Year 1 of the contract is never discounted, whatever his status:

> Worth Today = sum of Team pays*t* / 1.08^(*t* - 1)

**Flat salary equivalent** spreads that cost evenly: Worth Today divided by the sum of the discount factors gives the annual salary; times the years gives the total.

### 6. Signed extensions

For deals already signed, each remaining projected season is priced at market value and compared with what is still owed at the deal's average annual value.

### Sources

- WAR projections: FanGraphs Depth Charts (2027)
- Contracts and service time: Spotrac, Baseball Reference
- Arbitration shares, $/WAR, inflation and discount rate: project assumptions, adjustable in the sidebar
