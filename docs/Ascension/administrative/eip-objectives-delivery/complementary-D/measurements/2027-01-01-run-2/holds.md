---
id: 368ba09e-af19-4569-819f-e719d7769844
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
| holds | t_total (s) | 50 | 2.561 | 2.906 | 3.614 | 970 | p95 < 5.0 s | **Pass** |

---

## Stages (median seconds per run)

### holds

| Stage | Median (s) | Share |
| --- | --- | --- |
| read | 0.022 | 1% |
| yolo_onnx | 2.326 | 91% |
| colors | 0.221 | 9% |

Bottleneck: **yolo_onnx**. Slowest item: `wall-06.jpg`.

