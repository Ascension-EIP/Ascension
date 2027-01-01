---
id: 537998bb-3d61-4d9a-8550-ecc04b45bb0f
---

:::success
**Version:** 1.0
DON'T EDIT THIS FILE !
:::

# AI pipelines benchmark — 2027-01-02

Commit `c48d4d49` (uncommitted changes), AMD Ryzen AI 9 HX 370 w/ Radeon 890M (8 threads, limited to 3 CPUs), Python 3.11.16, 5 repetitions, dataset `resources/benchmark`.

---

## Indicators

| Pipeline | Indicator | Runs | Median | p95 | Max | Peak RSS (MB) | Target | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| pathfinding | t_total (s) | 25 | 11.630 | 12.039 | 12.133 | 3799 | p95 < 20.0 s, max < 30.0 s | **Pass** |

---

## Stages (median seconds per run)

### pathfinding

| Stage | Median (s) | Share |
| --- | --- | --- |
| read | 0.030 | 0% |
| depth | 10.093 | 87% |
| wall | 1.124 | 10% |
| beta | 0.368 | 3% |
| pose | 0.002 | 0% |

Bottleneck: **depth**. Slowest item: `wall-06.jpg`.

