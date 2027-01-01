---
id: a31e1aab-082e-40af-a336-6bdeff687007
---

:::success
**Version:** 1.0
DON'T EDIT THIS FILE !
:::

# AI pipelines benchmark — 2027-01-01

Commit `c48d4d49` (uncommitted changes), AMD Ryzen AI 9 HX 370 w/ Radeon 890M (8 threads, limited to 3 CPUs), Python 3.11.16, 5 repetitions, dataset `resources/benchmark`.

---

## Indicators

| Pipeline | Indicator | Runs | Median | p95 | Max | Peak RSS (MB) | Target | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| pathfinding | t_total (s) | 25 | 11.931 | 13.444 | 13.904 | 3808 | p95 < 20.0 s, max < 30.0 s | **Pass** |

---

## Stages (median seconds per run)

### pathfinding

| Stage | Median (s) | Share |
| --- | --- | --- |
| read | 0.030 | 0% |
| depth | 10.270 | 86% |
| wall | 1.128 | 10% |
| beta | 0.412 | 4% |
| pose | 0.002 | 0% |

Bottleneck: **depth**. Slowest item: `wall-06.jpg`.

