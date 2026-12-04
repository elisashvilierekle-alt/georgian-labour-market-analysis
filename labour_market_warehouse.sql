-- Georgian Labour Market (1998-2025) - Star Schema & Analytical Views
-- Database: georgia_labour_market

-- 1. Staging table
DROP TABLE IF EXISTS stg_clean_long CASCADE;
CREATE TABLE stg_clean_long (
    indicator_raw   VARCHAR(100),
    sex_raw         VARCHAR(20),
    year_raw        INT,
    value_raw       NUMERIC(18, 6),
    unit_raw        VARCHAR(50),
    ilo_regime_raw  VARCHAR(20)
);

-- Import CSV before running inserts:
-- COPY stg_clean_long FROM 'C:/Users/Public/clean_long.csv' DELIMITER ',' CSV HEADER;

-- 2. Dimension & Fact tables
DROP TABLE IF EXISTS fact_labour_indicators CASCADE;
DROP TABLE IF EXISTS dim_year CASCADE;
DROP TABLE IF EXISTS dim_sex CASCADE;
DROP TABLE IF EXISTS dim_indicator CASCADE;

CREATE TABLE dim_year (
    year_id             INT PRIMARY KEY,
    ilo_regime          VARCHAR(20) NOT NULL,
    icls_standard       VARCHAR(30) NOT NULL,
    is_projection       BOOLEAN NOT NULL,
    methodology_break   BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE dim_sex (
    sex_id      SERIAL PRIMARY KEY,
    sex_name    VARCHAR(20) UNIQUE NOT NULL
);

CREATE TABLE dim_indicator (
    indicator_id    SERIAL PRIMARY KEY,
    indicator_name  VARCHAR(100) UNIQUE NOT NULL,
    unit            VARCHAR(30) NOT NULL,
    category        VARCHAR(40) NOT NULL
);

CREATE TABLE fact_labour_indicators (
    fact_id         SERIAL PRIMARY KEY,
    year_id         INT NOT NULL REFERENCES dim_year(year_id),
    sex_id          INT NOT NULL REFERENCES dim_sex(sex_id),
    indicator_id    INT NOT NULL REFERENCES dim_indicator(indicator_id),
    metric_value    NUMERIC(18, 6) NOT NULL,
    UNIQUE (year_id, sex_id, indicator_id)
);

-- 3. Populate dimensions & fact table
INSERT INTO dim_year (year_id, ilo_regime, icls_standard, is_projection, methodology_break)
SELECT DISTINCT
    year_raw,
    CASE WHEN year_raw < 2010 THEN 'Pre-2010' ELSE 'Post-2010' END,
    CASE WHEN year_raw < 2010 THEN '13th ICLS' ELSE '19th/20th ICLS' END,
    (year_raw = 2025),
    (year_raw = 2010)
FROM stg_clean_long
ORDER BY year_raw;

INSERT INTO dim_sex (sex_name)
SELECT DISTINCT TRIM(sex_raw)
FROM stg_clean_long
ORDER BY 1;

INSERT INTO dim_indicator (indicator_name, unit, category)
SELECT DISTINCT
    TRIM(indicator_raw),
    INITCAP(TRIM(unit_raw)),
    CASE
        WHEN TRIM(indicator_raw) IN ('Total 15 + population', 'Labour force', 'Population outside the labour force')
            THEN 'Population & Supply'
        WHEN TRIM(indicator_raw) IN ('Employed', 'Hired', 'Self-employed', 'Not-identified worker', 'Unemployed')
            THEN 'Employment Status'
        ELSE 'Rates'
    END
FROM stg_clean_long
ORDER BY 1;

INSERT INTO fact_labour_indicators (year_id, sex_id, indicator_id, metric_value)
SELECT
    s.year_raw,
    dx.sex_id,
    di.indicator_id,
    s.value_raw
FROM stg_clean_long s
JOIN dim_sex dx ON TRIM(s.sex_raw) = dx.sex_name
JOIN dim_indicator di ON TRIM(s.indicator_raw) = di.indicator_name;

-- 4. Analytical & Audit Views
DROP VIEW IF EXISTS vw_observed_labour_trends;
DROP VIEW IF EXISTS vw_regime_trends_and_peaks;
DROP VIEW IF EXISTS vw_gender_gap_summary;
DROP VIEW IF EXISTS vw_data_quality_audit;

CREATE VIEW vw_data_quality_audit AS
WITH indicator_values AS (
    SELECT
        dy.year_id,
        dy.ilo_regime,
        ds.sex_name,
        MAX(CASE WHEN di.indicator_name = 'Labour force' THEN f.metric_value END) AS labour_force,
        MAX(CASE WHEN di.indicator_name = 'Employed' THEN f.metric_value END) AS employed,
        MAX(CASE WHEN di.indicator_name = 'Unemployed' THEN f.metric_value END) AS unemployed,
        MAX(CASE WHEN di.indicator_name = 'Hired' THEN f.metric_value END) AS hired,
        MAX(CASE WHEN di.indicator_name = 'Self-employed' THEN f.metric_value END) AS self_employed,
        MAX(CASE WHEN di.indicator_name = 'Not-identified worker' THEN f.metric_value END) AS unidentified_worker
    FROM fact_labour_indicators f
    JOIN dim_year dy ON f.year_id = dy.year_id
    JOIN dim_sex ds ON f.sex_id = ds.sex_id
    JOIN dim_indicator di ON f.indicator_id = di.indicator_id
    GROUP BY dy.year_id, dy.ilo_regime, ds.sex_name
),
reconciliation AS (
    SELECT *,
        ABS(labour_force - (employed + unemployed)) AS lf_diff,
        ABS(employed - (hired + self_employed + unidentified_worker)) AS employment_diff
    FROM indicator_values
)
SELECT *,
    CASE
        WHEN lf_diff IS NULL OR employment_diff IS NULL THEN 'MISSING DATA'
        WHEN lf_diff <= 0.001 AND employment_diff <= 0.001 THEN 'PASS'
        ELSE 'FLAG'
    END AS audit_status
FROM reconciliation;

CREATE VIEW vw_regime_trends_and_peaks AS
SELECT
    dy.year_id,
    dy.ilo_regime,
    dy.is_projection,
    ds.sex_name,
    di.indicator_name,
    di.unit,
    f.metric_value,
    CASE
        WHEN COUNT(*) OVER (
            PARTITION BY di.indicator_name, ds.sex_name, dy.ilo_regime
            ORDER BY dy.year_id
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) = 3
        THEN ROUND(
            AVG(f.metric_value) OVER (
                PARTITION BY di.indicator_name, ds.sex_name, dy.ilo_regime
                ORDER BY dy.year_id
                ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
            ), 2
        )
    END AS rolling_3yr_avg,
    DENSE_RANK() OVER (
        PARTITION BY di.indicator_name, ds.sex_name, dy.ilo_regime
        ORDER BY f.metric_value DESC
    ) AS rank_within_regime
FROM fact_labour_indicators f
JOIN dim_year dy ON f.year_id = dy.year_id
JOIN dim_sex ds ON f.sex_id = ds.sex_id
JOIN dim_indicator di ON f.indicator_id = di.indicator_id;

CREATE VIEW vw_observed_labour_trends AS
SELECT
    year_id,
    ilo_regime,
    is_projection,
    sex_name,
    indicator_name,
    unit,
    metric_value,
    rolling_3yr_avg,
    DENSE_RANK() OVER (
        PARTITION BY indicator_name, sex_name, ilo_regime
        ORDER BY metric_value DESC
    ) AS rank_within_regime
FROM vw_regime_trends_and_peaks
WHERE is_projection = FALSE;

CREATE VIEW vw_gender_gap_summary AS
SELECT
    dy.year_id,
    dy.ilo_regime,
    dy.is_projection,
    ROUND(MAX(CASE WHEN ds.sex_name = 'Men' AND di.indicator_name = 'Labour force participation rate, percentage' THEN f.metric_value END), 2) AS male_lfpr_pct,
    ROUND(MAX(CASE WHEN ds.sex_name = 'Women' AND di.indicator_name = 'Labour force participation rate, percentage' THEN f.metric_value END), 2) AS female_lfpr_pct,
    ROUND(
        MAX(CASE WHEN ds.sex_name = 'Men' AND di.indicator_name = 'Labour force participation rate, percentage' THEN f.metric_value END) -
        MAX(CASE WHEN ds.sex_name = 'Women' AND di.indicator_name = 'Labour force participation rate, percentage' THEN f.metric_value END), 2
    ) AS lfpr_gender_gap_pp,
    ROUND(MAX(CASE WHEN ds.sex_name = 'Men' AND di.indicator_name = 'Unemployment rate, percentage' THEN f.metric_value END), 2) AS male_unemp_pct,
    ROUND(MAX(CASE WHEN ds.sex_name = 'Women' AND di.indicator_name = 'Unemployment rate, percentage' THEN f.metric_value END), 2) AS female_unemp_pct,
    ROUND(MAX(CASE WHEN ds.sex_name = 'Women' AND di.indicator_name = 'Population outside the labour force' THEN f.metric_value END), 1) AS inactive_women_k
FROM fact_labour_indicators f
JOIN dim_year dy ON f.year_id = dy.year_id
JOIN dim_sex ds ON f.sex_id = ds.sex_id
JOIN dim_indicator di ON f.indicator_id = di.indicator_id
GROUP BY dy.year_id, dy.ilo_regime, dy.is_projection;

-- 5. Audit check (returns 0 rows if clean)
SELECT * FROM vw_data_quality_audit WHERE audit_status <> 'PASS';