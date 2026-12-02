# Investigation playbook

How I would work the alerts this project produces, written as the short guide a fraud investigations team keeps next to its case queue. Every figure comes from [`sql/05_investigations.sql`](../sql/05_investigations.sql) on Day 2, the day the rule never saw. The full queue is in [`results/case_queue.csv`](../results/case_queue.csv).

## 1. Intake and triage

Every payment scoring 3 or 4 points opens a case (172 cases on Day 2). Cases go into one of two lanes:

| Lane | Rule | Cases | Confirmed fraud | Hit rate | Confirmed fraud value |
|---|---|---|---|---|---|
| Escalate | all 4 signals fired, or amount ≥ €500 | 120 | 112 | 93.3% | €13,287 |
| Standard review | 3 signals, under €500 | 52 | 46 | 88.5% | €2,160 |
| All cases | | 172 | 158 | 91.9% | €15,447 |

Within a lane, cases are worked strongest evidence first, then largest amount first.

## 2. Working a case

For each case, before deciding:

1. **Read the alert:** amount, time, and which of the four signals fired (`signals_fired`).
2. **Check the customer's history:** is this amount and time normal for them? This dataset has no customer ID, so in practice this step uses the bank's own transaction history.
3. **Contact the customer for any escalated case before blocking it.** The very first case in the queue, C-0001 (€25,691 at 22:00, all four signals), was a **genuine payment**. Blocking it without a call would have hurt a real customer.
4. **Decide and record:** confirmed fraud, false alarm, or escalate to a senior investigator. Write the case note (template below).
5. **On confirmed fraud:** block the card, start recovery with the receiving bank or merchant, and tag the case with its typology so trends can be counted.

## 3. Case note template

```
Case ID:          C-0002
Opened:           Day 2, 18:00     Lane: Escalate
Payment:          €1,504.93
Signals fired:    V14, V17, V12, V10 (4 of 4)
Checks done:      history reviewed; customer contacted; merchant checked
Finding:          Confirmed fraud
Typology:         Daytime, normal hours / high value
Action:           card blocked; recovery request sent; customer reimbursed
Control note:     high-value payment caught only because all 4 signals fired
```

## 4. Fraud trends (Day 2)

| Typology | Frauds | Value | Caught by the rule | No signal at all |
|---|---|---|---|---|
| Card testing (≤ €1) | 70 | €45 | 81.4% | 6 |
| Night-time (00:00-05:59) | 44 | €3,714 | 90.9% | 4 |
| Daytime, normal value | 80 | €7,719 | 66.3% | 16 |
| High value (≥ €500) | 17 | €15,411 | **47.1%** | 7 |

- **High-value fraud is the biggest gap.** 17 payments carry €15,411, more than half of Day 2's fraud value (€26,889), and the rule catches fewer than half of them.
- **Card testing is a third of all fraud cases (70) but only €45.** Its value is as an early warning: small test payments usually come before larger fraud on the same card.
- **Daytime fraud at normal amounts hides best.** It looks like ordinary spending, and a third of it gets through.

## 5. The blind spot

33 frauds worth €8,570 fired no signal at all. Their median amount is €19.95, and 20 of the 33 happened between 08:00 and 20:00. A rule built only on these four transaction features cannot see them.

## 6. Control recommendations

1. **Add a value-based rule for high amounts.** Send every payment above €500 with at least one signal to the Escalate lane, instead of waiting for three. This targets the 47% catch rate on high-value fraud.
2. **Call back before blocking escalated cases.** C-0001 shows the highest-scoring case can still be genuine.
3. **Add velocity checks once card IDs are available:** several payments of €1 or less on one card within minutes should trigger a review of that card's next payments.
4. **No single signal carries the decision.** Each of the four fires in 91-93% confirmed-fraud cases when it appears inside the queue. The combined points score is what separates fraud from genuine payments, so keep the rule as a combination, not four separate alerts.
5. **Review the false alarms monthly.** 14 of 172 cases were genuine. Their patterns are the cheapest way to tighten the rule without losing catches.

## Limits

The dataset labels which payments were fraud, so outcomes here are the labels, not real investigations. Recovery amounts and time-to-detect cannot be measured because the data has no card, customer or merchant IDs.
