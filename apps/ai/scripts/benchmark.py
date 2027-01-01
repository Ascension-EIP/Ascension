# @date 2027-01-01
# @file benchmark.py
# @brief Measures the 3 performance indicators of objective D on a fixed dataset and writes a dated report.
# @project Ascension
# @author Gianni TUERO <gianni.tuero@epitech.eu>
# @copyright (c) 2027 Ascension
# @status done
"""Benchmark of the AI pipelines (docs: complementary-D/axis-and-indicators.md).

Indicators, each timed with ``time.perf_counter()`` and split by stage to find the bottleneck:

1. Pose analysis 2D: ``RTF = t_pipeline_pose / d_video`` (target: p95 <= 1.0).
2. Hold detection (``holds.detect``): ``t_yolo_onnx + t_colors`` in seconds (target: p95 < 5 s).
3. Ghost Mode (``pathfinding.compute``): ``t_depth + t_wall + t_beta + t_pose`` in seconds
   (target: p95 < 20 s, max < 30 s). No RabbitMQ, database or storage.

Dataset layout (``--dataset``)::

    videos/*.mp4|mov|webm|ogv  climbing videos (pose)
    photos/*.jpg|*.png     wall photos (holds)
    routes/<name>.jpg      route photos (pathfinding), each with an optional
    routes/<name>.json     HoldDetectResult of the route (holds may carry start_limbs / finish_limbs,
                           optional "morphology": ClimberMorphology). Without it the holds are detected
                           once, untimed, and every hold is on the route.

Models are loaded and each pipeline is warmed up once (untimed) like a long-lived worker.
Output: ``<out>/<YYYY-MM-DD_HHMMSS>/`` with ``runs.csv`` (every run), ``summary.json`` and ``report.md``, plus
``profile-<pipeline>.txt`` (cProfile of one extra, untimed run of the slowest item) with ``--profile``.

Usage: moon run ai:benchmark -- --dataset resources/benchmark --repetitions 5
Protocol (CPU and memory limits of production): docs, complementary-D/measurement-protocol.md.
"""

import argparse
import cProfile
import csv
import io
import json
import os
import platform
import pstats
import statistics
import subprocess
import sys
import time
from collections.abc import Callable
from datetime import datetime
from importlib.metadata import version
from pathlib import Path

VIDEOS = ("*.mp4", "*.mov", "*.webm", "*.ogv")
PHOTOS = ("*.jpg", "*.jpeg", "*.png")
#: Pipeline -> (indicator, unit, p95 target, max target). Targets are strict upper bounds except pose (<=).
TARGETS = {
    "pose": ("RTF", "x", 1.0, None),
    "holds": ("t_total", "s", 5.0, None),
    "pathfinding": ("t_total", "s", 20.0, 30.0),
}
DEFAULT_MORPHOLOGY = {"height_cm": 175.0, "arm_span_cm": 178.0}


def p95(values: list[float]) -> float:
    """95th percentile (inclusive: interpolated between the samples, never above the max)."""
    return statistics.quantiles(values, n=20, method="inclusive")[-1] if len(values) > 1 else values[0]


def timed(stages: dict[str, float], name: str, fn: Callable, *args):
    start = time.perf_counter()
    out = fn(*args)
    stages[name] = time.perf_counter() - start
    return out


def reset_peak_rss() -> None:
    """Restart the peak memory counter of the process (Linux only), so that each pipeline has its own peak."""
    Path("/proc/self/clear_refs").write_text("5")


def peak_rss_mb() -> float:
    """Peak physical memory (RSS) of the process since `reset_peak_rss`."""
    line = next(line for line in Path("/proc/self/status").read_text().splitlines() if line.startswith("VmHWM"))
    return round(int(line.split()[1]) / 1024, 1)


def cpu_quota() -> float | None:
    """CPU limit of the process (cgroup v2, set by Docker ``cpus`` or systemd ``CPUQuota``), None without limit."""
    group = Path("/sys/fs/cgroup") / Path("/proc/self/cgroup").read_text().strip().rsplit(":", 1)[-1].lstrip("/")
    limits = [(folder / "cpu.max").read_text().split() for folder in (group, *group.parents) if (folder / "cpu.max").exists()]
    return min((int(quota) / int(period) for quota, period in limits if quota != "max"), default=None)


def profile(runner, item: Path) -> str:
    """The 40 functions with the highest cumulative time, for one run of ``item``."""
    profiler, text = cProfile.Profile(), io.StringIO()
    profiler.runcall(runner, item)
    pstats.Stats(profiler, stream=text).sort_stats("cumulative").print_stats(40)
    return text.getvalue()


def files(folder: Path, patterns: tuple[str, ...]) -> list[Path]:
    return sorted(p for pattern in patterns for p in folder.glob(pattern))


# --- Pipelines: each returns a callable running one item and returning its stage durations. ---


def pose_runner():
    from shared.models import AnalysisResult
    from worker._1_mediapipe._1_pose_skeleton import PoseSkeleton
    from worker._1_mediapipe._2_pose_filter import filter_frames
    from worker._1_mediapipe._3_pose_metrics import compute_metrics
    from worker._1_mediapipe._4_pose_movements import detect_movements

    def run(video: Path) -> dict[str, float]:  # same chain as `detect_pose`, split in two stages
        s: dict[str, float] = {}
        raw = timed(s, "skeleton", lambda: PoseSkeleton().process(str(video)).result)
        timed(s, "analysis", lambda: AnalysisResult.model_validate(detect_movements(compute_metrics(filter_frames(raw)))))
        return s

    return run


def holds_runner():
    from worker._3_holds._0_hold_detect import read_image, to_result
    from worker.runtime import get_hold_segmenter

    segmenter = get_hold_segmenter()

    def run(photo: Path) -> dict[str, float]:  # same chain as `detect_holds`
        s: dict[str, float] = {}
        image = timed(s, "read", read_image, photo)
        segments = timed(s, "yolo_onnx", segmenter, image)
        timed(s, "colors", to_result, image, segments)
        return s

    return run


def pathfinding_runner():
    from shared.models import BetaPreference, ClimberMorphology
    from worker._3_holds._0_hold_detect import detect_holds, read_image
    from worker._4_pathfinding._0_wall import estimate_wall
    from worker._4_pathfinding._1_depth import depth_model_path
    from worker._4_pathfinding._4_pathfinding import (
        find_beta_for_route,
        photo_holds_from_dicts,
        pose_steps,
    )
    from worker.runtime import get_depth_estimator, get_hold_segmenter

    estimator, model = get_depth_estimator(), Path(depth_model_path()).stem
    routes: dict[Path, tuple] = {}

    def route(photo: Path) -> tuple:
        """Holds and morphology of a route, read (or detected) once."""
        if photo not in routes:
            sidecar = photo.with_suffix(".json")
            data = json.loads(sidecar.read_text()) if sidecar.exists() else detect_holds(photo, get_hold_segmenter()).model_dump(mode="json")
            holds = photo_holds_from_dicts(data["holds"])
            morphology = ClimberMorphology.model_validate(data.get("morphology") or DEFAULT_MORPHOLOGY)
            routes[photo] = holds, [h.polygon for h in holds], morphology
        return routes[photo]

    def run(photo: Path) -> dict[str, float]:  # `pathfinding` CLI: estimate_photo_wall, then compute_pathfinding
        holds, polygons, morphology = route(photo)
        s: dict[str, float] = {}
        image = timed(s, "read", read_image, photo)
        depth, focal = timed(s, "depth", estimator, image)
        wall = timed(s, "wall", estimate_wall, depth, focal, polygons, None, model)
        steps = timed(s, "beta", find_beta_for_route, holds, wall, False, None, morphology, BetaPreference.EASY)
        timed(s, "pose", pose_steps, steps, holds, wall, morphology.height_cm, image.shape[1::-1])
        return s

    return run


def video_duration(path: Path) -> float:
    import cv2

    cap = cv2.VideoCapture(str(path))
    try:
        fps, frames = cap.get(cv2.CAP_PROP_FPS), cap.get(cv2.CAP_PROP_FRAME_COUNT)
    finally:
        cap.release()
    if fps <= 0 or frames <= 0:
        raise ValueError(f"{path.name}: unknown duration")
    return frames / fps


# --- Measures, statistics and report. ---


def measure(pipeline: str, items: list[Path], runner, repetitions: int) -> list[dict]:
    runner(items[0])  # warm-up: first ONNX / MediaPipe inferences are slower than a running worker
    durations = {item: video_duration(item) for item in items} if pipeline == "pose" else {}
    rows = []
    for rep in range(1, repetitions + 1):
        for item in items:
            stages = runner(item)
            total = sum(stages.values())
            row = {"pipeline": pipeline, "item": item.name, "repetition": rep, "total_s": round(total, 4)}
            if pipeline == "pose":
                row |= {"video_s": round(durations[item], 3), "indicator": round(total / durations[item], 4)}
            else:
                row["indicator"] = round(total, 4)
            rows.append(row | {f"{k}_s": round(v, 4) for k, v in stages.items()})
            print(f"[{pipeline}] {rep}/{repetitions} {item.name}: {row['indicator']:.3f} {TARGETS[pipeline][1]}", file=sys.stderr)
    return rows


def summarize(pipeline: str, rows: list[dict]) -> dict:
    name, unit, target_p95, target_max = TARGETS[pipeline]
    values = [r["indicator"] for r in rows]
    stages = [k for k in rows[0] if k.endswith("_s") and k not in ("total_s", "video_s")]
    total = statistics.median(r["total_s"] for r in rows)
    medians = {k[:-2]: statistics.median(r[k] for r in rows) for k in stages}
    per_item = {i: statistics.median(r["indicator"] for r in rows if r["item"] == i) for i in dict.fromkeys(r["item"] for r in rows)}
    median_p95, worst = p95(values), max(values)
    passed = median_p95 <= target_p95 if pipeline == "pose" else median_p95 < target_p95
    if target_max is not None:
        passed = passed and worst < target_max
    return {
        "indicator": name,
        "unit": unit,
        "runs": len(rows),
        "median": round(statistics.median(values), 4),
        "p95": round(median_p95, 4),
        "max": round(worst, 4),
        "target_p95": target_p95,
        "target_max": target_max,
        "passed": passed,
        "stages_median_s": {k: round(v, 4) for k, v in medians.items()},
        "stages_share": {k: round(v / total, 3) if total else 0.0 for k, v in medians.items()},
        "bottleneck": max(medians, key=medians.get),
        "slowest_item": max(per_item, key=per_item.get),
        "per_item_median": {k: round(v, 4) for k, v in per_item.items()},
    }


def environment(dataset: Path, repetitions: int) -> dict:
    def git(*args: str) -> str:
        return subprocess.run(["git", *args], check=False, capture_output=True, text=True, cwd=Path(__file__).parent).stdout.strip()

    cpuinfo = Path("/proc/cpuinfo")
    models = [line.split(":", 1)[1].strip() for line in cpuinfo.read_text().splitlines() if line.startswith("model name")] if cpuinfo.exists() else []
    cpu = models[0] if models else platform.processor()
    return {
        "date": datetime.now().isoformat(timespec="seconds"),
        "commit": git("rev-parse", "--short", "HEAD"),
        "dirty": bool(git("status", "--porcelain")),
        "host": platform.node(),
        "cpu": cpu,
        "cpu_count": len(os.sched_getaffinity(0)),
        "cpu_quota": cpu_quota(),
        "python": platform.python_version(),
        "versions": {p: version(p) for p in ("onnxruntime", "mediapipe", "opencv-contrib-python", "numpy")},
        "dataset": str(dataset),
        "repetitions": repetitions,
    }


def markdown(env: dict, summary: dict) -> str:
    lines = [
        ":::success",
        "**Version:** 1.0",
        "DON'T EDIT THIS FILE !",
        ":::",
        "",
        f"# AI pipelines benchmark — {env['date'][:10]}",
        "",
        (
            f"Commit `{env['commit']}`{' (uncommitted changes)' if env['dirty'] else ''}, {env['cpu']} ({env['cpu_count']} threads, "
            f"{'limited to ' + format(env['cpu_quota'], 'g') + ' CPUs' if env['cpu_quota'] else 'no CPU limit'}), "
            f"Python {env['python']}, {env['repetitions']} repetitions, dataset `{env['dataset']}`."
        ),
        "",
        "---",
        "",
        "## Indicators",
        "",
        "| Pipeline | Indicator | Runs | Median | p95 | Max | Peak RSS (MB) | Target | Result |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
    ]
    for pipeline, s in summary.items():
        target = f"p95 {'<=' if pipeline == 'pose' else '<'} {s['target_p95']} {s['unit']}" + (f", max < {s['target_max']} {s['unit']}" if s["target_max"] else "")
        lines.append(
            f"| {pipeline} | {s['indicator']} ({s['unit']}) | {s['runs']} | {s['median']:.3f} | {s['p95']:.3f} | {s['max']:.3f} | {s['peak_rss_mb']:.0f} | {target} | {'**Pass**' if s['passed'] else '**Fail**'} |"
        )
    lines += ["", "---", "", "## Stages (median seconds per run)", ""]
    for pipeline, s in summary.items():
        lines += [f"### {pipeline}", "", "| Stage | Median (s) | Share |", "| --- | --- | --- |"]
        lines += [f"| {k} | {v:.3f} | {s['stages_share'][k]:.0%} |" for k, v in s["stages_median_s"].items()]
        lines += ["", f"Bottleneck: **{s['bottleneck']}**. Slowest item: `{s['slowest_item']}`.", ""]
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--dataset", type=Path, default=Path("resources/benchmark"))
    parser.add_argument("--out", type=Path, default=Path("benchmarks"))
    parser.add_argument("--repetitions", type=int, default=5)
    parser.add_argument("--only", nargs="+", choices=list(TARGETS), default=list(TARGETS))
    parser.add_argument("--profile", action="store_true", help="also write the cProfile of the slowest item of each pipeline")
    args = parser.parse_args()

    sources = {
        "pose": (files(args.dataset / "videos", VIDEOS), pose_runner),
        "holds": (files(args.dataset / "photos", PHOTOS), holds_runner),
        "pathfinding": (files(args.dataset / "routes", PHOTOS), pathfinding_runner),
    }
    rows, summary, profiles = [], {}, {}
    for pipeline in args.only:
        items, make_runner = sources[pipeline]
        if not items:
            sys.exit(f"{pipeline}: no file in {args.dataset} (see the dataset layout in scripts/benchmark.py)")
        reset_peak_rss()
        runner = make_runner()
        measured = measure(pipeline, items, runner, args.repetitions)
        rows += measured
        summary[pipeline] = summarize(pipeline, measured) | {"peak_rss_mb": peak_rss_mb()}
        if args.profile:
            slowest = summary[pipeline]["slowest_item"]
            profiles[pipeline] = profile(runner, next(i for i in items if i.name == slowest))

    env = environment(args.dataset, args.repetitions)
    out = args.out / datetime.now().strftime("%Y-%m-%d_%H%M%S")
    out.mkdir(parents=True)
    with (out / "runs.csv").open("w", newline="") as f:
        columns = list(dict.fromkeys(k for r in rows for k in r))
        writer = csv.DictWriter(f, columns, restval="")
        writer.writeheader()
        writer.writerows(rows)
    (out / "summary.json").write_text(json.dumps({"environment": env, "indicators": summary}, indent=2))
    for pipeline, text in profiles.items():
        (out / f"profile-{pipeline}.txt").write_text(text)
    (out / "report.md").write_text(markdown(env, summary) + "\n")
    print(markdown(env, summary))
    print(f"\nWrote {out}", file=sys.stderr)


if __name__ == "__main__":
    main()
