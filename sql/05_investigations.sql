-- Q5. From alert to case: how an investigations team would work the Day-2 alerts.
-- Every alert at 3+ points becomes a case. Cases are worked in priority order
-- (strongest evidence first, then the most money at risk), and each one gets an
-- outcome from the label, which stands in for the investigator's finding.

CREATE OR REPLACE TABLE case_queue AS
SELECT
    'C-' || LPAD(ROW_NUMBER() OVER (ORDER BY points DESC, amount DESC)::VARCHAR, 4, '0') AS case_id,
    txn_id, hour, ROUND(amount, 2) AS amount_eur, points,
    CONCAT_WS(', ',
        CASE WHEN v14 < t14 THEN 'V14' END, CASE WHEN v17 < t17 THEN 'V17' END,
        CASE WHEN v12 < t12 THEN 'V12' END, CASE WHEN v10 < t10 THEN 'V10' END) AS signals_fired,
    CASE WHEN points = 4 OR amount >= 500 THEN 'Escalate' ELSE 'Standard review' END AS triage,
    CASE WHEN is_fraud = 1 THEN 'Confirmed fraud' ELSE 'False alarm - close' END AS outcome
FROM scored, thresholds
WHERE day = 1 AND points >= 3;

-- 1. Case outcomes by triage lane
SELECT COALESCE(triage, 'All cases') AS triage,
       COUNT(*)                                                   AS cases,
       COUNT(*) FILTER (outcome = 'Confirmed fraud')              AS confirmed_fraud,
       COUNT(*) FILTER (outcome <> 'Confirmed fraud')             AS false_alarms,
       ROUND(100.0 * COUNT(*) FILTER (outcome = 'Confirmed fraud') / COUNT(*), 1) AS hit_rate_pct,
       ROUND(SUM(amount_eur) FILTER (outcome = 'Confirmed fraud')) AS confirmed_fraud_eur
FROM case_queue GROUP BY ROLLUP (triage) ORDER BY triage NULLS LAST;

-- 2. Fraud typologies on Day 2: which kinds of fraud the rule catches and which it misses
CREATE OR REPLACE TABLE day2_fraud AS
SELECT *,
       CASE WHEN amount <= 1   THEN '1. Card testing (<= EUR 1)'
            WHEN amount >= 500 THEN '4. High value (>= EUR 500)'
            WHEN hour < 6      THEN '2. Night-time (00:00-05:59)'
            ELSE                    '3. Daytime, normal value' END AS typology
FROM scored WHERE day = 1 AND is_fraud = 1;

SELECT typology,
       COUNT(*)                                        AS frauds,
       ROUND(SUM(amount))                              AS fraud_eur,
       COUNT(*) FILTER (points >= 3)                   AS caught_by_rule,
       ROUND(100.0 * COUNT(*) FILTER (points >= 3) / COUNT(*), 1) AS caught_pct,
       COUNT(*) FILTER (points = 0)                    AS no_signal_at_all
FROM day2_fraud GROUP BY typology ORDER BY typology;

-- 3. The blind spot: Day-2 fraud that fired no signal at all
SELECT COUNT(*)                                           AS missed_frauds,
       ROUND(SUM(amount))                                 AS missed_eur,
       ROUND(MEDIAN(amount), 2)                           AS median_eur,
       COUNT(*) FILTER (amount <= 1)                      AS at_or_under_1_eur,
       COUNT(*) FILTER (hour BETWEEN 8 AND 20)            AS during_business_hours
FROM day2_fraud WHERE points = 0;

-- 4. Which signals tell real fraud apart from false alarms inside the case queue
SELECT s.signal,
       COUNT(*) FILTER (c.outcome = 'Confirmed fraud' AND c.signals_fired LIKE '%' || s.signal || '%')     AS in_confirmed_cases,
       COUNT(*) FILTER (c.outcome <> 'Confirmed fraud' AND c.signals_fired LIKE '%' || s.signal || '%')    AS in_false_alarms,
       ROUND(100.0 * COUNT(*) FILTER (c.outcome = 'Confirmed fraud' AND c.signals_fired LIKE '%' || s.signal || '%')
             / NULLIF(COUNT(*) FILTER (c.signals_fired LIKE '%' || s.signal || '%'), 0), 1)                AS hit_rate_when_fired_pct
FROM case_queue c, (VALUES ('V14'), ('V17'), ('V12'), ('V10')) s(signal)
GROUP BY s.signal ORDER BY s.signal;

-- 5. The first ten cases in the queue, as an investigator would see them
SELECT case_id, hour, amount_eur, points, signals_fired, triage, outcome
FROM case_queue ORDER BY case_id LIMIT 10;
