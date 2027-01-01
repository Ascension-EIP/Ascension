---
id: 7bbd7cc1-2e15-4e2a-9b46-3a5fb7f8fed2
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
| pose | RTF (x) | 25 | 0.539 | 0.573 | 0.592 | 859 | p95 <= 1.0 x | **Pass** |

---

## Stages (median seconds per run)

### pose

| Stage | Median (s) | Share |
| --- | --- | --- |
| skeleton | 11.425 | 99% |
| analysis | 0.137 | 1% |

Bottleneck: **skeleton**. Slowest item: `video-01.ogv`.

