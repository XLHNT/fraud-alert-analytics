"""End-to-end run: download data -> SQL analysis -> model benchmark -> charts -> results/.

    pip install -r requirements.txt
    python run.py
"""
import pathlib
import urllib.request

import duckdb
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.preprocessing import StandardScaler

ROOT = pathlib.Path(__file__).resolve().parent
DATA = ROOT / "data" / "creditcard.parquet"
OUT = ROOT / "results"
# OpenML dataset 1597: ULB Machine Learning Group credit-card fraud data (public)
SOURCE = "https://data.openml.org/datasets/0000/1597/dataset_1597.pq"
REVIEW_COST_EUR = 5  # assumed analyst cost per alert reviewed; change to your team's figure
QUEUE_SIZES = [50, 100, 200, 400, 800, 1600]

if not DATA.exists():
    DATA.parent.mkdir(exist_ok=True)
    print("downloading dataset (~73 MB)...")
    urllib.request.urlretrieve(SOURCE, DATA)

OUT.mkdir(exist_ok=True)
db = duckdb.connect()
db.execute(f"SET VARIABLE review_cost_eur = {REVIEW_COST_EUR}")
db.execute(f"""
CREATE TABLE txn AS
SELECT ROW_NUMBER() OVER () AS txn_id, Time AS seconds, Amount AS amount, Class::INT AS is_fraud,
       (Time >= 86400)::INT AS day, (FLOOR(Time / 3600) % 24)::INT AS hour,
       {", ".join(f"V{i} AS v{i}" for i in range(1, 29))}
FROM read_parquet('{DATA.as_posix()}')
""")
assert db.sql("SELECT COUNT(*), SUM(is_fraud) FROM txn").fetchall()[0] == (284807, 492), "unexpected dataset"

report = []


def emit(title, rel):
    lines = [f"\n## {title}", " | ".join(rel.columns)]
    lines += [" | ".join(str(v) for v in row) for row in rel.fetchall()]
    print("\n".join(lines))
    report.extend(lines)


for path in sorted((ROOT / "sql").glob("*.sql")):
    statements = [s.strip() for s in path.read_text(encoding="utf-8").split(";\n") if s.strip()]
    for i, stmt in enumerate(statements, 1):
        body = "\n".join(l for l in stmt.splitlines() if not l.lstrip().startswith("--"))
        if body.lstrip().upper().startswith(("CREATE", "SET")):
            db.execute(stmt)
        else:
            emit(f"{path.stem} #{i}", db.sql(stmt))

db.execute(f"COPY (SELECT * FROM case_queue ORDER BY case_id) TO '{(OUT / 'case_queue.csv').as_posix()}' (HEADER)")

# --- Model benchmark: logistic regression trained on Day 1, scored on Day 2 -------------
features = [f"v{i}" for i in range(1, 29)] + ["ln(amount + 1)"]
train = np.array(db.sql(f"SELECT {', '.join(features)}, is_fraud FROM txn WHERE day = 0").fetchall())
test = np.array(db.sql(f"SELECT {', '.join(features)}, is_fraud, amount FROM scored WHERE day = 1 ORDER BY txn_id").fetchall())
scaler = StandardScaler().fit(train[:, :-1])
model = LogisticRegression(max_iter=2000, class_weight="balanced").fit(scaler.transform(train[:, :-1]), train[:, -1])
model_score = model.predict_proba(scaler.transform(test[:, :-2]))[:, 1]
y, amt = test[:, -2], test[:, -1]
rule_rank = np.array(db.sql("SELECT ROW_NUMBER() OVER (ORDER BY points DESC, v14 ASC) FROM scored WHERE day = 1 ORDER BY txn_id").fetchall())[:, 0]


def at_k(order, k):
    top = order[:k]
    return int(y[top].sum()), round(100 * y[top].sum() / y.sum(), 1), round(100 * y[top].sum() / k, 1), round(amt[top][y[top] == 1].sum())


rule_order = np.argsort(rule_rank)
model_order = np.argsort(-model_score)
lines = ["\n## Model benchmark on Day 2 (same queue sizes)",
         "alerts_per_day | rule_frauds | rule_recall_pct | model_frauds | model_recall_pct | model_precision_pct | model_fraud_eur_stopped"]
curve = []
for k in QUEUE_SIZES:
    r, m = at_k(rule_order, k), at_k(model_order, k)
    curve.append((k, r[1], m[1]))
    lines.append(f"{k} | {r[0]} | {r[1]} | {m[0]} | {m[1]} | {m[2]} | {m[3]}")
print("\n".join(lines))
report.extend(lines)
assert 0 < curve[-1][2] <= 100 and curve[-1][1] >= curve[0][1]  # self-check: recall grows with queue size

# --- Charts ----------------------------------------------------------------------------
hourly = db.sql("SELECT hour, 1000.0 * AVG(is_fraud) FROM txn GROUP BY 1 ORDER BY 1").fetchall()
fig, ax = plt.subplots(figsize=(8, 3.5))
ax.bar([h for h, _ in hourly], [r for _, r in hourly], color="#c0392b")
ax.axhline(1000 * 492 / 284807, color="#333", lw=1, ls="--", label="average")
ax.set(xlabel="Hour since capture start (~hour of day)", ylabel="Frauds per 1,000 transactions",
       title="Fraud concentrates in the night hours")
ax.legend(frameon=False)
for s in ("top", "right"):
    ax.spines[s].set_visible(False)
fig.tight_layout()
fig.savefig(OUT / "fraud_by_hour.png", dpi=150)

fig, ax = plt.subplots(figsize=(6, 4))
ks = [c[0] for c in curve]
ax.plot(ks, [c[1] for c in curve], marker="o", label="SQL points rule", color="#2c3e50")
ax.plot(ks, [c[2] for c in curve], marker="o", label="Logistic regression", color="#27ae60")
ax.set_xscale("log")
ax.set_xticks(ks, [str(k) for k in ks])
ax.set(xlabel="Alerts reviewed per day", ylabel="% of Day-2 frauds caught", ylim=(0, 100),
       title="Fraud caught vs review capacity (unseen day)")
ax.legend(frameon=False)
for s in ("top", "right"):
    ax.spines[s].set_visible(False)
fig.tight_layout()
fig.savefig(OUT / "capacity_curve.png", dpi=150)

(OUT / "summary.txt").write_text("\n".join(report).strip() + "\n", encoding="utf-8")
print("\nwrote results/summary.txt, fraud_by_hour.png, capacity_curve.png")
