"""Statistics of the benchmark script (scripts/benchmark.py): p95 and pass/fail against the targets."""

import importlib.util
from pathlib import Path

_spec = importlib.util.spec_from_file_location(
    "benchmark", Path(__file__).parents[1] / "scripts" / "benchmark.py"
)
benchmark = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(benchmark)


def _rows(values: list[float]) -> list[dict]:
    return [
        {
            "item": f"r{i % 2}",
            "indicator": v,
            "total_s": v,
            "depth_s": v * 0.7,
            "beta_s": v * 0.3,
        }
        for i, v in enumerate(values)
    ]


def test_p95_interpolates_and_never_exceeds_the_max():
    assert benchmark.p95([1.0]) == 1.0
    assert benchmark.p95(list(range(1, 21))) == 19.05
    assert benchmark.p95([1.0, 2.0]) <= 2.0


def test_pathfinding_fails_on_max_even_with_a_good_p95():
    summary = benchmark.summarize("pathfinding", _rows([5.0] * 39 + [31.0]))
    assert summary["p95"] < 20.0 and summary["max"] == 31.0
    assert not summary["passed"]
    assert summary["bottleneck"] == "depth"
    assert benchmark.summarize("pathfinding", _rows([5.0] * 10))["passed"]


def test_pose_target_is_inclusive():
    assert benchmark.summarize("pose", _rows([1.0] * 5))["passed"]
    assert not benchmark.summarize("pose", _rows([1.1] * 5))["passed"]


def test_peak_rss_restarts_for_each_pipeline():
    block = bytearray(200 * 1024 * 1024)
    high = benchmark.peak_rss_mb()
    del block
    benchmark.reset_peak_rss()
    assert benchmark.peak_rss_mb() < high - 150
