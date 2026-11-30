-- Q1. How big is the fraud problem? Volume, rate and money at risk, per day.
SELECT
    CASE WHEN day IS NULL THEN 'Both days' WHEN day = 0 THEN 'Day 1 (tuning)' ELSE 'Day 2 (test)' END AS period,
    COUNT(*)                                   AS transactions,
    SUM(is_fraud)                              AS frauds,
    ROUND(100.0 * AVG(is_fraud), 3)            AS fraud_rate_pct,
    ROUND(SUM(amount) FILTER (is_fraud = 1))   AS fraud_amount_eur,
    ROUND(100.0 * SUM(amount) FILTER (is_fraud = 1) / SUM(amount), 3) AS fraud_share_of_value_pct
FROM txn
GROUP BY ROLLUP (day)
ORDER BY day NULLS LAST;
