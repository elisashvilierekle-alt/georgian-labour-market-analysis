# Georgian Labour Market Analysis (1998–2025): Structural Breaks, Gender Dynamics & Forecasting

An end-to-end data analytics and econometrics pipeline analyzing 28 years of Georgian labour market indicators (National Statistics Office of Georgia / GeoStat). This project integrates **PostgreSQL** dimensional modeling, **Python** interrupted time-series regression and forecasting, **Power BI** interactive visualization, and **Excel** financial/statistical modeling.

---

## Key Analytical Findings

1. **2010 ICLS Methodological Structural Break ($p < 0.001$):**
   * Segmented regression confirms that Georgia's transition from the 13th to the 19th/20th ICLS labour statistics standard in 2010—which reclassified subsistence agricultural workers out of self-employment—caused a statistically significant level shift across every core indicator:
     * **Total Employed:** $-748.25\text{k}$ level shift ($p < 0.0001$); regime mean shifted from $1,708.08\text{k}$ (pre-2010) to $1,265.17\text{k}$ (post-2010).
     * **Self-Employed:** $-550.95\text{k}$ level shift ($p < 0.0001$); regime mean dropped from $1,028.04\text{k}$ to $426.12\text{k}$.
     * **Unemployment Rate:** $+27.83\text{ pp}$ level shift ($p < 0.0001$), moving the regime average from $14.21\%$ to $21.29\%$ before steadily declining over the following decade.
2. **Persistent Gender Participation Gap (~20 pp):**
   * Between 2010 and 2024, male labour force participation consistently exceeded female participation by roughly $20\text{ percentage points}$ ($19.68\text{ pp}$ in 2010 vs. $21.39\text{ pp}$ in 2024).
   * Ordinary Least Squares (OLS) trend estimation shows no statistically significant narrowing over the post-2010 regime ($\beta = +0.068\text{ pp/year}$, $r = 0.195$, $p = 0.4864$).
3. **2025 Projection Backtest (95% Prediction Interval Validation):**
   * All four primary 2025 projections fall squarely within the $95\%$ OLS prediction intervals trained on 2010–2024 post-break data:
     * **Employed:** $1,389.65\text{k}$ vs. expected $1,348.78\text{k}$ $[1,240.79, 1,456.77]$
     * **Hired:** $961.10\text{k}$ vs. expected $953.69\text{k}$ $[861.21, 1,046.17]$
     * **Unemployment Rate:** $13.88\%$ vs. expected $14.07\%$ $[10.92, 17.22]$
     * **Labour Force Participation Rate:** $54.46\%$ vs. expected $52.70\%$ $[48.82, 56.59]$

---

## Visual Outputs

### 1. Employment Composition Across the 2010 Structural Break
![Employment Composition Across the 2010 Break](fig1_structural_break.png)

### 2. Labour Force Participation by Sex & 2025 Projection
![Gender Participation Gap and 2025 Forecast](fig2_gender_gap_and_forecast.png)

---

## Repository Architecture

```text
├── labour_market_warehouse.sql                    # PostgreSQL star schema, data quality audit & analytical views
├── labour_market_analysis.py                      # Segmented regression, gender gap OLS & 2025 PI backtest
├── georgia_labour_market.pbix                   # Interactive 4-quadrant Power BI Desktop report
├── georgia_labour_market_dashboard.pdf            # Static executive dashboard export
├── Georgian_Labour_Market_Analysis_1998_2025.xlsx # Multi-tab spreadsheet modeling workbook
├── fig1_structural_break.png                      # High-resolution structural break visualization
├── fig2_gender_gap_and_forecast.png               # High-resolution gender participation visualization
├── requirements.txt                               # Python package dependencies
└── README.md                                      # Project documentation