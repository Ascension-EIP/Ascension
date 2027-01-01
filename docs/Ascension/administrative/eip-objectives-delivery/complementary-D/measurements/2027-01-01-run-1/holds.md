---
id: 2a619062-6795-4e01-9e11-76172bb2decf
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
| holds | t_total (s) | 50 | 2.548 | 3.118 | 3.636 | 968 | p95 < 5.0 s | **Pass** |

---

## Stages (median seconds per run)

### holds

| Stage | Median (s) | Share |
| --- | --- | --- |
| read | 0.021 | 1% |
| yolo_onnx | 2.304 | 90% |
| colors | 0.218 | 8% |

Bottleneck: **yolo_onnx**. Slowest item: `wall-02.jpg`.

