# @date 2027-01-01
# @file render_synthetic_walls.py
# @brief Renders 3 synthetic climbing walls whose geometry is known exactly.
# @project Ascension
# @author Gianni TUERO <gianni.tuero@epitech.eu>
# @copyright (c) 2027 Ascension
# @status done
"""Synthetic walls to compare wall geometry methods (state of the art, issue #254).

Three walls of 3 m wide, seen by a level 26 mm equivalent phone camera: vertical, 30 degrees overhang,
and two panels (vertical then 35 degrees overhang). Scenes are ray cast, so distances and angles are exact,
but the pictures are NOT photos: an error measured on them does not replace one measured in a gym.

Output (``--out``): ``<wall>.jpg`` and ``annotations.json``, the format of ``worker depth-eval`` plus the
camera and the panels (``angle_deg``: 0 vertical, positive overhang; ``polygon``: corners in pixels).
Red marks A, B, C are flat and lie at 0.5/1, 2.5/1 and 0.5/3 m (right/up) along the surface.

Usage: uv run python scripts/render_synthetic_walls.py
"""

import argparse
import json
from itertools import combinations
from pathlib import Path

import cv2
import numpy as np

W, H = 1512, 2016
FOCAL = 26 * np.hypot(W, H) / np.hypot(36, 24)
WIDTH_M, CAMERA_Y, GRID_M = 3.0, 1.5, 0.2
MARKS = {"A": (0.5, 1.0), "B": (2.5, 1.0), "C": (0.5, 3.0)}
#: Wall -> (camera distance to the base, [(length along the surface in m, angle in degrees)] from the floor up).
WALLS = {
    "vertical": (4.5, [(4.0, 0.0)]),
    "overhang-30": (5.5, [(4.0, 30.0)]),
    "two-panels-0-35": (5.0, [(1.5, 0.0), (2.5, 35.0)]),
}
LIGHTS = np.array([[-1.6, 4.3, 5.0], [-0.9, 4.5, 5.4], [1.5, 4.4, 5.2]])


def build(sections: list[tuple[float, float]]) -> list[dict]:
    """Panels from the floor up. World frame in metres: x right, y up, z from the wall to the camera."""
    panels, origin, start = [], np.array([-WIDTH_M / 2, 0.0, 0.0]), 0.0
    for length, angle in sections:
        a = np.radians(angle)
        up = np.array([0.0, np.cos(a), np.sin(a)])
        panels.append({"origin": origin, "up": up, "normal": np.array([0.0, -np.sin(a), np.cos(a)]), "start": start, "length": length, "angle": angle})
        origin, start = origin + length * up, start + length
    return panels


def surface_point(panels: list[dict], right: float, along: float) -> tuple[np.ndarray, dict]:
    p = next(p for p in panels if along <= p["start"] + p["length"] + 1e-9)
    return p["origin"] + np.array([right, 0, 0]) + (along - p["start"]) * p["up"], p


def project(point: np.ndarray, camera: np.ndarray) -> list[float]:
    d = point - camera
    return [round(float(W / 2 - FOCAL * d[0] / d[2]), 2), round(float(H / 2 + FOCAL * d[1] / d[2]), 2)]


def make_holds(panels: list[dict], rng: np.random.Generator) -> list[dict]:
    """Twelve holds, each made of three overlapping ellipsoids, away from the marks and the folds."""
    holds, spots = [], [np.array(m) for m in MARKS.values()]
    folds = [p["start"] for p in panels[1:]]
    total = panels[-1]["start"] + panels[-1]["length"]
    while len(spots) < len(MARKS) + 12:
        spot = np.array([rng.uniform(0.25, WIDTH_M - 0.25), rng.uniform(0.35, total - 0.25)])
        if min(np.linalg.norm(spot - s) for s in spots) < 0.55 or any(abs(spot[1] - f) < 0.25 for f in folds):
            continue
        spots.append(spot)
        base, p = surface_point(panels, *spot)
        turn, size = rng.uniform(0, np.pi), rng.uniform(0.055, 0.11)
        right = np.array([1.0, 0, 0])
        u = np.cos(turn) * right + np.sin(turn) * p["up"]
        axes = np.stack([u, np.cross(p["normal"], u), p["normal"]])
        for shift, scale in ((-0.55, 0.75), (0.0, 1.0), (0.6, 0.65)):
            radii = size * scale * np.array([1.0, rng.uniform(0.6, 0.85), rng.uniform(0.5, 0.8)])
            holds.append({"center": base + shift * size * u, "axes": axes, "radii": radii})
    return holds


def hit_ellipsoid(origin: np.ndarray, direction: np.ndarray, hold: dict) -> np.ndarray:
    """Distance along the rays to the ellipsoid, inf without hit."""
    m = hold["axes"] / hold["radii"][:, None]
    o, d = (origin - hold["center"]) @ m.T, direction @ m.T
    a, b, c = (d * d).sum(-1), (o * d).sum(-1), (o * o).sum(-1) - 1
    disc = b * b - a * c
    t = (-b - np.sqrt(np.maximum(disc, 0))) / a
    return np.where((disc > 0) & (t > 1e-4), t, np.inf)


def window(center: np.ndarray, radius: float, camera: np.ndarray) -> np.ndarray:
    """Flat indices of the pixels around a point, to test a hold only where it or its shadow can be."""
    x, y = project(center, camera)
    r = radius * FOCAL / (camera[2] - center[2])
    rows, cols = np.arange(max(0, int(y - r)), min(H, int(y + r))), np.arange(max(0, int(x - r)), min(W, int(x + r)))
    return (rows[:, None] * W + cols).ravel()


def noise(rng: np.random.Generator, cells: int) -> np.ndarray:
    return cv2.resize(rng.normal(size=(cells, cells)).astype(np.float32), (1024, 1024), interpolation=cv2.INTER_CUBIC)


def render(panels: list[dict], holds: list[dict], camera: np.ndarray, rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray]:
    """Picture (BGR) and world point seen by each pixel."""
    x, y = np.meshgrid(np.arange(W), np.arange(H))
    rays = np.stack([(x - W / 2) / FOCAL, (H / 2 - y) / FOCAL, -np.ones_like(x, float)], -1).reshape(-1, 3)
    grain = 0.03 * noise(rng, 12) + 0.02 * noise(rng, 90) + 0.015 * noise(rng, 500)
    best = np.full(len(rays), np.inf)
    color, normal = np.zeros_like(rays), np.zeros_like(rays)

    def paint(t, mask, n, rgb):
        mask = mask & (t > 0) & (t < best)
        best[mask], normal[mask], color[mask] = t[mask], n if np.ndim(n) == 1 else n[mask], rgb if np.ndim(rgb) == 1 else rgb[mask]

    # Room: floor (blue mat near the wall), ceiling, back and side walls.
    for point, n, rgb in (
        ([0, 0, 0], [0, 1.0, 0], [0.16, 0.27, 0.50]),
        ([0, 4.9, 0], [0, -1.0, 0], [0.55, 0.55, 0.53]),
        ([0, 0, -0.1], [0, 0, 1.0], [0.42, 0.38, 0.34]),
        ([-3.2, 0, 0], [1.0, 0, 0], [0.60, 0.58, 0.54]),
        ([3.2, 0, 0], [-1.0, 0, 0], [0.60, 0.58, 0.54]),
    ):
        n = np.array(n)
        with np.errstate(divide="ignore", invalid="ignore"):
            t = (np.array(point) - camera) @ n / (rays @ n)
        paint(t, np.isfinite(t), n, np.array(rgb))

    for p in panels:
        t = (p["origin"] - camera) @ p["normal"] / (rays @ p["normal"])
        local = camera + t[:, None] * rays - p["origin"]
        right, along = local[:, 0], local @ p["up"] + p["start"]
        inside = (right >= 0) & (right <= WIDTH_M) & (along >= p["start"]) & (along <= p["start"] + p["length"])
        rgb = np.full_like(rays, 0.66) * np.array([1.0, 0.985, 0.95])
        rgb += grain[(along * 250).astype(int) % 1024, (right * 250).astype(int) % 1024][:, None]
        to_bolt = np.hypot((right + GRID_M / 2) % GRID_M - GRID_M / 2, (along + GRID_M / 2) % GRID_M - GRID_M / 2)
        rgb[to_bolt < 0.006] = 0.08
        rgb[np.minimum(right % 1.0, 1 - right % 1.0) < 0.0015] = 0.35  # joints between plywood sheets
        for mark in MARKS.values():
            rgb[np.hypot(right - mark[0], along - mark[1]) < 0.05] = (0.78, 0.07, 0.07)
        paint(t, inside, p["normal"], rgb)

    for hold in holds:
        near = window(hold["center"], 0.25, camera)
        t = hit_ellipsoid(camera, rays[near], hold)
        m = hold["axes"] / hold["radii"][:, None]
        with np.errstate(invalid="ignore"):
            n = ((camera + np.where(np.isfinite(t), t, 0)[:, None] * rays[near] - hold["center"]) @ m.T) @ m
        front = t < best[near]
        seen = near[front]
        best[seen], normal[seen], color[seen] = t[front], n[front] / np.linalg.norm(n[front], axis=1, keepdims=True), (0.10, 0.52, 0.22)

    points = camera + best[:, None] * rays
    light = np.full(len(rays), 0.42)
    start = points + 2e-3 * normal
    for source in LIGHTS:
        to_light = source - start
        distance = np.linalg.norm(to_light, axis=1)
        lit = np.maximum((normal * to_light).sum(1) / distance, 0)
        for hold in holds:
            near = window(hold["center"], 0.6, camera)
            lit[near[hit_ellipsoid(start[near], to_light[near], hold) < 1]] = 0
        light += 0.30 * lit
    picture = np.clip(color * light[:, None], 0, 1).reshape(H, W, 3) ** (1 / 1.25)
    picture = cv2.GaussianBlur(picture, (0, 0), 0.7) + rng.normal(0, 0.008, (H, W, 1))
    return (np.clip(picture, 0, 1)[..., ::-1] * 255).astype(np.uint8), points.reshape(H, W, 3)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--out", type=Path, default=Path("resources/synthetic-walls"))
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    annotations = []
    for seed, (name, (distance, sections)) in enumerate(WALLS.items()):
        rng, camera, panels = np.random.default_rng(seed), np.array([0.0, CAMERA_Y, distance]), build(sections)
        picture, points = render(panels, make_holds(panels, rng), camera, rng)
        marks = {k: surface_point(panels, *m)[0] for k, m in MARKS.items()}
        pixels = {k: project(p, camera) for k, p in marks.items()}
        for k, (px, py) in pixels.items():  # the picture really shows each mark where the annotation says
            assert np.linalg.norm(points[round(py), round(px)] - marks[k]) < 0.005, (name, k)
        cv2.imwrite(str(args.out / f"{name}.jpg"), picture, [cv2.IMWRITE_JPEG_QUALITY, 92])
        corners = [(0, 0), (WIDTH_M, 0), (WIDTH_M, 1), (0, 1)]
        annotations.append({
            "image": f"{name}.jpg",
            "synthetic": True,
            "focal_px": round(float(FOCAL), 2),
            "gravity": [0, 1, 0],
            "panels": [
                {"angle_deg": p["angle"], "length_cm": p["length"] * 100, "polygon": [project(p["origin"] + np.array([r, 0, 0]) + v * p["length"] * p["up"], camera) for r, v in corners]}
                for p in panels
            ],
            "pairs": [
                {"name": a + b, "a": pixels[a], "b": pixels[b], "distance_cm": round(float(np.linalg.norm(marks[a] - marks[b])) * 100, 2)}
                for a, b in combinations(MARKS, 2)
            ],
        })
        print(name, {p["name"]: p["distance_cm"] for p in annotations[-1]["pairs"]})
    (args.out / "annotations.json").write_text(json.dumps(annotations, indent=2) + "\n")


if __name__ == "__main__":
    main()
