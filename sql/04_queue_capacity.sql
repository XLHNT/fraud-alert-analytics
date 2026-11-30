-- Q4. A review team can only check K alerts a day. Which K, and what does each extra analyst buy?
-- Day-2 transactions are ranked by rule points, ties broken by the strongest single signal (v14).
-- shortcut: assumes a fixed review cost per alert (review_cost_eur); replace with the team's real cost.
WITH ranked AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY points DESC, v14 ASC) AS queue_position
    FROM scored WHERE day = 1
),
capacity(k) AS (VALUES (50), (100), (200), (400), (800), (1600))
SELECT
    k AS alerts_reviewed_per_day,
    COUNT(*) FILTER (queue_position <= k AND is_fraud = 1)                       AS frauds_caught,
    ROUND(100.0 * COUNT(*) FILTER (queue_position <= k AND is_fraud = 1) / SUM(is_fraud), 1) AS recall_pct,
    ROUND(100.0 * COUNT(*) FILTER (queue_position <= k AND is_fraud = 1) / k, 1)  AS precision_pct,
    ROUND(SUM(amount) FILTER (queue_position <= k AND is_fraud = 1))             AS fraud_eur_stopped,
    k * getvariable('review_cost_eur')                                           AS review_cost_eur,
    ROUND(SUM(amount) FILTER (queue_position <= k AND is_fraud = 1) - k * getvariable('review_cost_eur')) AS net_eur
FROM ranked, capacity
GROUP BY k ORDER BY k;
