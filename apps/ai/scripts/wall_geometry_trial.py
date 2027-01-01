# @date 2027-01-02
# @file wall_geometry_trial.py
# @brief First trial of 3 wall geometry approaches on the synthetic walls (state of the art, issue #254).
# @project Ascension
# @author Gianni TUERO <gianni.tuero@epitech.eu>
# @copyright (c) 2027 Ascension
# @status done
"""Error on the distances and the angles of `render_synthetic_walls.py`, for three approaches.

- A: MoGe-2 alone (what the worker does today: focal and scale guessed by the model).
- B: MoGe-2 with the real focal, scaled by the height of the phone at the foot of the wall.
- C: no model. The four corners of each panel, the focal, gravity and the height of the phone.

B and C are replayed with wrong inputs (phone height, tilt, focal, corners), because real ones are never perfect.
This is a feasibility trial, not the decision prototype: the foot of the wall and the corners are read from the
annotations. Nothing detects them yet, and the pictures are synthetic.

Usage: uv run python scripts/render_synthetic_walls.py && uv run python scripts/wall_geometry_trial.py
"""

import json
from pathlib import Path

import cv2
import numpy as np

from worker._4_pathfinding._0_wall import unproject
from worker.runtime import get_depth_estimator

FOLDER = Path("resources/synthetic-walls")
HEIGHT_M = 1.5  # height of the camera in render_synthetic_walls.py
#: name -> (focal factor, phone height in m, unnoticed tilt in degrees, corner noise in pixels)
CASES = {
    "exact inputs": (1.0, HEIGHT_M, 0.0, 0.0),
    "height +10 cm": (1.0, HEIGHT_M + 0.1, 0.0, 0.0),
    "height -10 cm": (1.0, HEIGHT_M - 0.1, 0.0, 0.0),
    "tilt +2 deg": (1.0, HEIGHT_M, 2.0, 0.0),
    "tilt -2 deg": (1.0, HEIGHT_M, -2.0, 0.0),
    "focal +5 %": (1.05, HEIGHT_M, 0.0, 0.0),
    "corners 5 px": (1.0, HEIGHT_M, 0.0, 5.0),
}


def errors(entry: dict, locate) -> list[float]:
    """Signed relative error of each annotated distance, ``locate`` giving the 3D point of a pixel."""
    return [float(np.linalg.norm(locate(p["a"]) - locate(p["b"]))) * 100 / p["distance_cm"] - 1 for p in entry["pairs"]]


def panel_angle(points: np.ndarray, gravity: np.ndarray) -> float:
    """Angle from vertical (positive overhang) of the plane fitted on the points of one panel."""
    normal = np.linalg.svd(points - points.mean(0), full_matrices=False)[2][2]
    return float(np.degrees(np.arcsin(normal @ gravity * -np.sign(normal[2]))))


def with_depth(entry: dict, points: np.ndarray, gravity: np.ndarray, scale_at_foot) -> tuple[list[float], list[float]]:
    height, width = points.shape[:2]

    def locate(q):
        return points[round(q[1]), round(q[0])]

    scale = scale_at_foot(locate)
    angles = []
    for panel in entry["panels"]:
        mask = np.zeros((height, width), np.uint8)
        cv2.fillPoly(mask, [np.round(panel["polygon"]).astype(np.int32)], 1)
        inside = points[::8, ::8][cv2.erode(mask, np.ones((41, 41)))[::8, ::8] > 0]
        angles.append(panel_angle(inside[np.isfinite(inside).all(1)], gravity))
    return [(1 + e) * scale - 1 for e in errors(entry, locate)], angles


def with_corners(entry: dict, ray, gravity: np.ndarray, phone_height: float, noise: np.ndarray) -> tuple[list[float], list[float]]:
    """Each panel is a rectangle: its two sides meet at a vanishing point, which gives its direction."""
    planes, angles = [], []
    left, right = (ray(c) for c in np.array(entry["panels"][0]["polygon"])[:2] + noise[0][:2])
    left, right = (r * phone_height / (r @ gravity) for r in (left, right))  # the foot of the wall is on the floor
    across, foot = right - left, (left + right) / 2
    for panel, shift in zip(entry["panels"], noise, strict=True):
        corners = np.array(panel["polygon"]) + shift
        bl, br, tr, tl = (ray(c) for c in corners)
        up = np.cross(np.cross(bl, tl), np.cross(br, tr))
        up /= np.linalg.norm(up) * -np.sign(up @ gravity)
        normal = np.cross(across, up)
        normal /= np.linalg.norm(normal) * -np.sign(normal[2])
        planes.append((normal, foot, corners))
        angles.append(float(np.degrees(np.arcsin(normal @ gravity))))
        top = (tl + tr) / 2
        foot = top * (normal @ foot) / (normal @ top)  # the next panel starts where this one ends

    def locate(q):
        normal, point, _ = next((p for p in planes if cv2.pointPolygonTest(p[2].astype(np.float32), tuple(q), False) >= 0), planes[-1])
        return ray(q) * (normal @ point) / (normal @ ray(q))

    return errors(entry, locate), angles


def show(name: str, distances, angles) -> None:
    print(f"  {name:24} distances {' '.join(f'{e:+5.0%}' for e in distances)}   angles {' '.join(f'{a:5.1f}' for a in angles)}")


def main() -> None:
    estimator, rng = get_depth_estimator(), np.random.default_rng(0)
    for entry in json.loads((FOLDER / "annotations.json").read_text()):
        image = cv2.imread(str(FOLDER / entry["image"]))
        height, width = image.shape[:2]
        print(f"\n{entry['image']}, true angles {[p['angle_deg'] for p in entry['panels']]}")

        depth, focal = estimator(image)
        show("A", *with_depth(entry, unproject(depth, focal), np.array([0, 1.0, 0]), lambda _: 1.0))
        clouds = {}
        for name, (factor, phone_height, tilt, noise) in CASES.items():
            focal = entry["focal_px"] * factor
            gravity = np.array([0, np.cos(np.radians(tilt)), np.sin(np.radians(tilt))])

            def ray(q, focal=focal, width=width, height=height):
                return np.array([(q[0] - width / 2) / focal, (q[1] - height / 2) / focal, 1.0])

            if noise == 0:
                if factor not in clouds:
                    clouds[factor] = unproject(estimator(image, focal)[0], focal)
                left, right = entry["panels"][0]["polygon"][:2]
                foot = np.array([(left[0] + right[0]) / 2, left[1]])
                distance = phone_height / (ray(foot) @ gravity)
                show(f"B {name}", *with_depth(entry, clouds[factor], gravity, lambda at, foot=foot, d=distance: d / at(foot - [0, 25])[2]))
            if noise == 0:
                show(f"C {name}", *with_corners(entry, ray, gravity, phone_height, np.zeros((len(entry["panels"]), 4, 2))))
                continue
            draws = [with_corners(entry, ray, gravity, phone_height, rng.normal(0, noise, (len(entry["panels"]), 4, 2))) for _ in range(200)]
            true_angles = [p["angle_deg"] for p in entry["panels"]]
            # 95th percentile of the absolute errors, for the distances then for the angles (not the angles themselves)
            show(f"C {name} (p95 err)", np.percentile(np.abs([d for d, _ in draws]), 95, axis=0), np.percentile(np.abs(np.array([a for _, a in draws]) - true_angles), 95, axis=0))


if __name__ == "__main__":
    main()
