"""
Georgian Labour Market Analysis (1998-2025)
Connects to the PostgreSQL data warehouse to:
1. Test for a 2010 methodological structural break (segmented regression).
2. Evaluate post-2010 gender participation gap trends (2010-2024).
3. Backtest the 2025 projection against a 2010-2024 OLS prediction interval.
4. Export summary charts for the repository README.
"""

import os
import pandas as pd
import matplotlib.pyplot as plt
from sqlalchemy import create_engine
import statsmodels.formula.api as smf
from scipy import stats

# Connect to PostgreSQL using an environment variable for the password
db_password = os.getenv("DB_PASSWORD")
if not db_password:
    raise ValueError("Set the DB_PASSWORD environment variable before running this script.")

engine = create_engine(
    f"postgresql+psycopg2://postgres:{db_password}@localhost:5432/georgia_labour_market"
)

df_observed = pd.read_sql("SELECT * FROM vw_observed_labour_trends;", engine)
df_all = pd.read_sql("SELECT * FROM vw_regime_trends_and_peaks;", engine)
df_gender = pd.read_sql("SELECT * FROM vw_gender_gap_summary;", engine)

print(f"Loaded {len(df_observed)} observed records and {len(df_gender)} annual gender-gap summaries.\n")

# 1. Interrupted Time Series: Did the 2010 ICLS methodology change cause a structural break?
indicators = [
    "Employed",
    "Self-employed",
    "Hired",
    "Unemployment rate, percentage",
    "Labour force participation rate, percentage",
]

print("--- 1. 2010 Structural Break Test (Total Population) ---")
for indicator in indicators:
    subset = (
        df_observed[
            (df_observed["indicator_name"] == indicator)
            & (df_observed["sex_name"] == "Total")
        ]
        .sort_values("year_id")
        .copy()
    )

    subset["time"] = subset["year_id"] - 1998
    subset["post_2010"] = (subset["year_id"] >= 2010).astype(int)
    subset["time_after_2010"] = subset["time"] * subset["post_2010"]

    model = smf.ols("metric_value ~ time + post_2010 + time_after_2010", data=subset).fit()

    pre_avg = subset[subset["year_id"] < 2010]["metric_value"].mean()
    post_avg = subset[subset["year_id"] >= 2010]["metric_value"].mean()
    level_shift = model.params["post_2010"]
    level_p = model.pvalues["post_2010"]
    slope_p = model.pvalues["time_after_2010"]

    verdict = "Significant break" if (level_p < 0.05 or slope_p < 0.05) else "No break"

    print(f"\n{indicator}")
    print(f"  Pre-2010 mean: {pre_avg:.2f} | Post-2010 mean: {post_avg:.2f}")
    print(f"  2010 level shift: {level_shift:+.2f} (p = {level_p:.4f}) | Slope change p = {slope_p:.4f} -> {verdict}")

# 2. Gender Participation Gap Trend (2010-2024 observed)
print("\n--- 2. Post-2010 Gender Participation Gap (2010-2024) ---")
post_gender = df_gender[
    (df_gender["year_id"] >= 2010) & (~df_gender["is_projection"])
].sort_values("year_id")

slope, _, r_val, p_val, _ = stats.linregress(
    post_gender["year_id"], post_gender["lfpr_gender_gap_pp"]
)

gap_2010 = post_gender.loc[post_gender["year_id"] == 2010, "lfpr_gender_gap_pp"].iloc[0]
gap_2024 = post_gender.loc[post_gender["year_id"] == 2024, "lfpr_gender_gap_pp"].iloc[0]

print(f"  2010 gap: {gap_2010:.2f} pp -> 2024 gap: {gap_2024:.2f} pp")
print(f"  Annual trend: {slope:+.3f} pp/year (r = {r_val:.3f}, p = {p_val:.4f})")

# 3. 2025 Projection Backtest (Post-2010 Regime OLS Prediction Interval)
print("\n--- 3. 2025 Projection Check (95% Prediction Interval from 2010-2024) ---")
forecast_metrics = [
    "Employed",
    "Hired",
    "Unemployment rate, percentage",
    "Labour force participation rate, percentage",
]

for metric in forecast_metrics:
    series = df_all[
        (df_all["indicator_name"] == metric)
        & (df_all["sex_name"] == "Total")
        & (df_all["year_id"] >= 2010)
    ].sort_values("year_id")

    train = series[~series["is_projection"]]
    proj_2025 = series[series["is_projection"]]["metric_value"].iloc[0]

    ols_fit = smf.ols("metric_value ~ year_id", data=train).fit()
    pred_frame = ols_fit.get_prediction(pd.DataFrame({"year_id": [2025]})).summary_frame(alpha=0.05)

    expected = pred_frame["mean"].iloc[0]
    low_95 = pred_frame["obs_ci_lower"].iloc[0]
    high_95 = pred_frame["obs_ci_upper"].iloc[0]
    status = "Within 95% PI" if (low_95 <= proj_2025 <= high_95) else "Outside 95% PI"

    print(f"  {metric}: 2025 Proj = {proj_2025:.2f} | Trend Expected = {expected:.2f} [{low_95:.2f}, {high_95:.2f}] -> {status}")

# 4. Export Clean Portfolio Charts
plt.rcParams.update({"axes.spines.top": False, "axes.spines.right": False, "font.size": 10})

# Chart 1: Employment Composition Across the 2010 Structural Break
fig, ax = plt.subplots(figsize=(9, 4.8), dpi=300)
for label, color, style in [
    ("Total Employed", "#1f2937", "-"),
    ("Self-employed", "#d97706", "--"),
    ("Hired", "#2563eb", "-"),
]:
    col_name = "Employed" if label == "Total Employed" else label
    s = df_observed[(df_observed["indicator_name"] == col_name) & (df_observed["sex_name"] == "Total")].sort_values("year_id")
    ax.plot(s["year_id"], s["metric_value"], label=label, color=color, linestyle=style, linewidth=2.2)

ax.axvline(2009.5, color="#dc2626", linestyle=":", linewidth=1.6)
ax.text(2009.7, 1750, "2010 ICLS Methodology Break\n(Subsistence farming reclassified)", color="#dc2626", fontsize=9)
ax.set_title("Georgian Employment Composition (1998–2024 Observed)", fontweight="bold", pad=12)
ax.set_ylabel("Thousands of Persons")
ax.set_xlabel("Year")
ax.legend(frameon=False)
plt.tight_layout()
plt.savefig("fig1_structural_break.png")
plt.close()

# Chart 2: Male vs. Female Labour Force Participation Rate (1998-2025)
fig, ax = plt.subplots(figsize=(9, 4.8), dpi=300)
obs_g = df_gender[~df_gender["is_projection"]].sort_values("year_id")
proj_g = df_gender[df_gender["is_projection"]]

ax.plot(obs_g["year_id"], obs_g["male_lfpr_pct"], label="Men LFPR (%)", color="#1d4ed8", linewidth=2.2)
ax.plot(obs_g["year_id"], obs_g["female_lfpr_pct"], label="Women LFPR (%)", color="#be185d", linewidth=2.2)
ax.fill_between(obs_g["year_id"], obs_g["female_lfpr_pct"], obs_g["male_lfpr_pct"], color="#9ca3af", alpha=0.15, label="Participation Gap (~20 pp)")

ax.scatter(proj_g["year_id"], proj_g["male_lfpr_pct"], color="#1d4ed8", edgecolor="black", zorder=5, label="2025 Projection")
ax.scatter(proj_g["year_id"], proj_g["female_lfpr_pct"], color="#be185d", edgecolor="black", zorder=5)

ax.axvline(2009.5, color="#dc2626", linestyle=":", linewidth=1.6)
ax.set_title("Labour Force Participation by Sex & Persistent Gender Gap (1998–2025)", fontweight="bold", pad=12)
ax.set_ylabel("Participation Rate (%)")
ax.set_xlabel("Year")
ax.legend(frameon=False, loc="lower left")
plt.tight_layout()
plt.savefig("fig2_gender_gap_and_forecast.png")
plt.close()

print("\nSaved fig1_structural_break.png and fig2_gender_gap_and_forecast.png to project folder.")