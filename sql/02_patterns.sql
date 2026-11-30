-- Q2a. When does fraud happen? Fraud rate by hour since capture started (the data starts near midnight).
SELECT
    hour,
    COUNT(*)                          AS transactions,
    SUM(is_fraud)                     AS frauds,
    ROUND(1000.0 * AVG(is_fraud), 2)  AS frauds_per_1000,
    ROUND(AVG(is_fraud) / (SELECT AVG(is_fraud) FROM txn), 1) AS times_average
FROM txn
GROUP BY hour
ORDER BY hour;

-- Q2b. Are fraudulent payments bigger? Amount profile, fraud vs genuine.
SELECT
    CASE WHEN is_fraud = 1 THEN 'fraud' ELSE 'genuine' END AS type,
    COUNT(*)                                   AS transactions,
    ROUND(MEDIAN(amount), 2)                   AS median_eur,
    ROUND(AVG(amount), 2)                      AS mean_eur,
    ROUND(QUANTILE_CONT(amount, 0.9), 2)       AS p90_eur,
    ROUND(100.0 * AVG((amount <= 1)::INT), 1)  AS pct_at_or_under_1_eur
FROM txn
GROUP BY 1;

-- Q2c. Which anonymised features separate fraud best? (difference in means, in standard deviations)
UNPIVOT (
    SELECT
        (AVG(v17) FILTER (is_fraud = 1) - AVG(v17) FILTER (is_fraud = 0)) / STDDEV(v17) AS v17,
        (AVG(v14) FILTER (is_fraud = 1) - AVG(v14) FILTER (is_fraud = 0)) / STDDEV(v14) AS v14,
        (AVG(v12) FILTER (is_fraud = 1) - AVG(v12) FILTER (is_fraud = 0)) / STDDEV(v12) AS v12,
        (AVG(v10) FILTER (is_fraud = 1) - AVG(v10) FILTER (is_fraud = 0)) / STDDEV(v10) AS v10,
        (AVG(amount) FILTER (is_fraud = 1) - AVG(amount) FILTER (is_fraud = 0)) / STDDEV(amount) AS amount
    FROM txn WHERE day = 0
) ON COLUMNS(*) INTO NAME feature VALUE separation_sd
ORDER BY ABS(separation_sd) DESC;
