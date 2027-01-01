---
id: a2e5c16f-5bdb-433d-95e5-0e154e5c11e2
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
| pose | RTF (x) | 25 | 0.533 | 0.569 | 0.573 | 865 | p95 <= 1.0 x | **Pass** |

---

## Stages (median seconds per run)

### pose

| Stage | Median (s) | Share |
| --- | --- | --- |
| skeleton | 11.544 | 99% |
| analysis | 0.136 | 1% |

Bottleneck: **skeleton**. Slowest item: `video-04.ogv`.

