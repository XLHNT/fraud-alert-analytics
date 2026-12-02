# Fraud Alert Analytics

![SQL](https://img.shields.io/badge/SQL-DuckDB-blue) ![Python](https://img.shields.io/badge/Python-scikit--learn%20%7C%20matplotlib-yellow) ![Domain](https://img.shields.io/badge/Domain-Payments%20Fraud-red) ![Power BI](https://img.shields.io/badge/Power%20BI-Dashboard-yellow)

A fraud team can only review so many alerts a day. I wanted to know which transactions they should look at, how many reviews are worth doing, and whether a machine-learning model beats a simple SQL rule.

**Data:** 284,807 real European card transactions over two days in September 2013, **492 frauds (0.17%)**, published by the ULB Machine Learning Group and hosted on [OpenML (dataset 1597)](https://www.openml.org/d/1597). For privacy the features `V1`–`V28` are anonymised components. Amount and time are as recorded.

**One command:** `pip install -r requirements.txt && python run.py` downloads the data, runs every query in [`sql/`](sql/), trains the benchmark model, draws the charts and writes [`results/summary.txt`](results/summary.txt).

Every threshold and model weight is set on **Day 1 only**, and all performance numbers below are measured on **Day 2**, which the rules and model never saw.

![Power BI dashboard](powerbi/dashboard.png)

**Power BI:** open [`powerbi/Fraud Alert Dashboard.pbip`](powerbi/Fraud%20Alert%20Dashboard.pbip) in Power BI Desktop and click **Refresh**. The numbers are embedded in the file, so it needs no data download or connection.

---

## Key findings

### 1. Fraud is rare, small and mostly at night
- 0.17% of transactions, but €60,128 lost over two days.
- Fraudulent payments have a *lower* median (€9.25 vs €22.00), and **37% of frauds are €1 or less** against 11% of genuine payments: card-testing behaviour. Amount alone separates fraud poorly (0.11 SD).
- About 2 hours after capture starts, fraud runs at **9.9× the average rate**, and 4 hours in, 6×.

![Fraud by hour](results/fraud_by_hour.png)

### 2. A 4-signal SQL points rule is precise on an unseen day
Each signal fires when a value falls below the 0.5th percentile of Day-1 *genuine* traffic (no fraud labels used to set it):

| Alert when points ≥ | Alerts (Day 2) | Frauds caught | Recall | Precision | False alarms |
|---|---|---|---|---|---|
| 1 | 2,714 | 178 | 84.4% | 6.6% | 2,536 |
| 2 | 276 | 168 | 79.6% | 60.9% | 108 |
| **3** | **172** | **158** | **74.9%** | **91.9%** | **14** |
| 4 | 119 | 111 | 52.6% | 93.3% | 8 |

At 3 points, **9 in 10 alerts are real fraud** and three-quarters of all fraud is caught, with only 14 genuine customers flagged on Day 2.

### 3. Around 200 reviews a day is the sweet spot
Ranking Day-2 transactions by rule points:

| Reviews per day | Frauds caught | Recall | Precision | Fraud stopped | Net of review cost* |
|---|---|---|---|---|---|
| 100 | 95 | 45.0% | 95.0% | €10,616 | €10,116 |
| **200** | **165** | **78.2%** | **82.5%** | **€15,990** | **€14,990** |
| 400 | 174 | 82.5% | 43.5% | €16,482 | €14,482 |
| 800 | 177 | 83.9% | 22.1% | €17,490 | €13,490 |

\*Assumes €5 of analyst time per review (`REVIEW_COST_EUR` in `run.py`); change it to your team's real figure.

Doubling from 200 to 400 reviews catches only 9 more frauds, and the net figure goes down. **About 16% of frauds (32% of fraud value) never trigger any signal.** More reviewers won't find those; they need other signals, like device, velocity or merchant.

### 4. The SQL rule holds up against an ML model
A class-weighted logistic regression on all 29 features, trained on Day 1:

![Capacity curve](results/capacity_curve.png)

| Reviews per day | SQL rule recall | Model recall |
|---|---|---|
| 100 | 45.0% | 45.5% |
| 200 | **78.2%** | 69.2% |
| 400 | 82.5% | 81.0% |

At 200 reviews a day the 4-signal rule catches **19 more frauds** than the model, and anyone in operations can read it. I would run the rule in production and keep the model scoring in the background until it beats the rule on fresh data. With two days of data I can't say yet whether the rule's edge lasts.

### 5. From alert to case: what an investigations team would do with the alerts
Every Day-2 alert at 3+ points becomes a case (172), triaged into two lanes and worked strongest evidence first. The full queue is in [`results/case_queue.csv`](results/case_queue.csv), and the workflow, case-note template and control recommendations are in [`docs/investigation_playbook.md`](docs/investigation_playbook.md).

| Fraud type (Day 2) | Frauds | Value | Caught by the rule |
|---|---|---|---|
| Card testing (≤ €1) | 70 | €45 | 81.4% |
| Night-time (00:00-05:59) | 44 | €3,714 | 90.9% |
| Daytime, normal value | 80 | €7,719 | 66.3% |
| High value (≥ €500) | 17 | €15,411 | **47.1%** |

- **High-value fraud is the gap that costs most.** 17 payments hold more than half of the day's fraud value, and the rule catches fewer than half. My first recommendation is to escalate any payment over €500 that fires even one signal.
- **The top case in the queue was genuine.** Case C-0001 (€25,691, all four signals) was a real customer, so escalated cases should get a call-back before the card is blocked.
- **33 frauds worth €8,570 fired no signal at all**, mostly ordinary-looking daytime payments (median €19.95). A rule built only on transaction features can't see them; velocity checks per card would be the next control.

---

## How this maps to a fraud team's work
| Fraud-ops question | Where it's answered |
|---|---|
| What does fraud look like here? | `sql/02_patterns.sql` |
| False positives vs false negatives of a rule | `sql/03_rule_evaluation.sql` |
| Review-queue sizing and cost | `sql/04_queue_capacity.sql` |
| Is ML worth it over rules? | model benchmark in `run.py` |
| Case triage, investigation notes, fraud trends, control gaps | `sql/05_investigations.sql`, `docs/investigation_playbook.md` |

## Repository structure
```
fraud-alert-analytics/
├── run.py                    # end-to-end pipeline
├── sql/
│   ├── 01_baseline.sql       # volume, rate, money at risk (ROLLUP)
│   ├── 02_patterns.sql       # hour, amount, feature separation (UNPIVOT)
│   ├── 03_rule_evaluation.sql# Day-1 thresholds -> Day-2 precision/recall
│   ├── 04_queue_capacity.sql # top-K review queue with cost (window functions)
│   └── 05_investigations.sql # case queue, triage lanes, fraud typologies, blind spot
├── docs/investigation_playbook.md  # how to work the cases; control recommendations
├── results/                  # summary.txt + charts (regenerated by run.py)
└── requirements.txt
```

## Limits
- Two days of data: a longer history would show whether the rule's edge holds week to week.
- `V1`–`V28` are anonymised, so the rule can't be read as "merchant X" or "device Y". On real data the same method works on named features.
- Hours are counted from the start of capture. The dataset doesn't give clock time, though the overnight dip in volume suggests capture started near midnight.

---

**Analyst:** Isuekebho Excel · [GitHub](https://github.com/XLHNT)
Other projects: [Credit Risk](https://github.com/XLHNT/credit-risk-analysis) · [MTN Nigeria Churn](https://github.com/XLHNT/MTN-Nigeria-Customer-Churn-Analysis) · [ER Wait Times](https://github.com/XLHNT/ER-Wait-Time-Analysis)

Data: Dal Pozzolo, Caelen, Johnson & Bontempi, "Calibrating Probability with Undersampling for Unbalanced Classification", IEEE CIDM 2015 (ULB Machine Learning Group). MIT License for code.
