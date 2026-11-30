-- Q3. Build a points-based alert rule on Day 1, then judge it only on Day 2.
-- Each signal fires when a value is below the 0.5th percentile of Day-1 *genuine* traffic,
-- so the thresholds never see Day-2 data or any fraud label.
CREATE OR REPLACE TABLE thresholds AS
SELECT
    QUANTILE_CONT(v14, 0.005) AS t14,
    QUANTILE_CONT(v17, 0.005) AS t17,
    QUANTILE_CONT(v12, 0.005) AS t12,
    QUANTILE_CONT(v10, 0.005) AS t10
FROM txn WHERE day = 0 AND is_fraud = 0;

CREATE OR REPLACE TABLE scored AS
SELECT txn.*,
       (v14 < t14)::INT + (v17 < t17)::INT + (v12 < t12)::INT + (v10 < t10)::INT AS points
FROM txn, thresholds;

-- How each "alert if points >= k" rule performs on unseen Day 2
SELECT
    k AS alert_if_points_at_least,
    COUNT(*) FILTER (points >= k)                                         AS alerts,
    COUNT(*) FILTER (points >= k AND is_fraud = 1)                        AS frauds_caught,
    ROUND(100.0 * COUNT(*) FILTER (points >= k AND is_fraud = 1) / SUM(is_fraud), 1)  AS recall_pct,
    ROUND(100.0 * COUNT(*) FILTER (points >= k AND is_fraud = 1)
                / NULLIF(COUNT(*) FILTER (points >= k), 0), 1)            AS precision_pct,
    COUNT(*) FILTER (points >= k AND is_fraud = 0)                        AS false_alarms,
    ROUND(100.0 * SUM(amount) FILTER (points >= k AND is_fraud = 1)
                / SUM(amount) FILTER (is_fraud = 1), 1)                   AS fraud_value_caught_pct
FROM scored, (VALUES (1), (2), (3), (4)) r(k)
WHERE day = 1
GROUP BY k ORDER BY k;
