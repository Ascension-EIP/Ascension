# @date 2026-11-25
# @file test_producer_pathfinding.py
# @brief The pathfinding part of the producer: seed a pathfinding on a route, publish pathfinding.compute.requested.
# @project Ascension
# @author Gianni TUERO <gianni.tuero@epitech.eu>
# @copyright (c) 2026 Ascension
# @status done
import json
from unittest.mock import MagicMock

import pytest

import producer
from shared.models import (
    BetaPreference,
    ClimberMorphology,
    PathfindingComputeRequest,
    RoutingKey,
)


@pytest.fixture
def sent(monkeypatch):
    broker = MagicMock()
    broker.setup_config.return_value.connect.return_value.setup_channel.return_value = (
        broker
    )
    monkeypatch.setattr(producer, "Broker", lambda: broker)
    return broker


def test_producer_pathfinding_publishes_a_typed_request(sent):
    producer.main(["pathfinding", "--job-id", "g"])
    sent.publish.assert_called_once_with(
        RoutingKey.PATHFINDING_COMPUTE_REQUESTED, PathfindingComputeRequest(job_id="g")
    )
    sent.connection.close.assert_called_once()


def test_producer_pathfinding_carries_the_preference(sent):
    producer.main(["pathfinding", "--job-id", "g", "--preference", "power"])
    sent.publish.assert_called_once_with(
        RoutingKey.PATHFINDING_COMPUTE_REQUESTED,
        PathfindingComputeRequest(job_id="g", preference=BetaPreference.POWER),
    )


def test_seed_pathfinding_inserts_a_pending_pathfinding_on_the_user_of_the_route():
    db = MagicMock()
    db.connection.execute.return_value.fetchone.side_effect = [
        ("user-id",),
        ("pathfinding-id",),
    ]
    seeded = producer.seed_pathfinding(
        "route-id", ClimberMorphology(height_cm=180, arm_span_cm=183), db
    )
    assert seeded == producer.SeededPathfinding("pathfinding-id", "user-id")
    select, insert = (c.args for c in db.connection.execute.call_args_list)
    assert "FROM routes" in select[0] and select[1] == ("route-id",)
    assert insert[0].startswith("INSERT INTO pathfindings") and insert[1][:2] == (
        "route-id",
        "user-id",
    )
    assert json.loads(insert[1][2]) == {"height_cm": 180.0, "arm_span_cm": 183.0}


def test_seed_pathfinding_on_an_unknown_route_fails():
    db = MagicMock()
    db.connection.execute.return_value.fetchone.return_value = None
    with pytest.raises(ValueError, match="route"):
        producer.seed_pathfinding("nope", db=db)


def test_producer_seed_pathfinding_prints_the_pathfinding_id(monkeypatch, capsys):
    monkeypatch.setattr(
        producer,
        "seed_pathfinding",
        lambda route_id, morphology=None, db=None: producer.SeededPathfinding(
            "pathfinding-id", "user-id"
        ),
    )
    producer.main(["seed-pathfinding", "--route-id", "r", "--height", "170"])
    assert "pathfinding_id=pathfinding-id" in capsys.readouterr().out
