"""The graph prompt's five-part layout, for every profile, with and without a measured briefing."""

from __future__ import annotations

from pathlib import Path

import pytest

from arise import profiles, prompt

SECTIONS = ["## 1. The task", "## 2. The robot and what it senses", "## 3. Rules", "## 4. How to build the graph",
            "## 5. How to test and finish"]
MEASURED = {
    "success": {"source": "Env._check_success", "predicate": "a AND b", "terms": {"a": "lid shut", "b": "pod in"}},
    "control": {"controller": "OSC", "control_freq_hz": 20.0},
    "graph_runtime": {"pose_contract": ["poses are in the robot-base frame"],
                      "tools": {"robot.get_ee_pose": "available; TCP pose", "robot.solve_ik": "not configured"},
                      "checkpoints": ["Sidecars are checkpoints/<subgraph>.py"]},
    "determinism": {"deterministic": True, "num_seeds": 3, "max_difference": 0.0},
}


class Backend:
    def runtime_notes(self, mode):
        return "Runtime note."

    def graph_view_command(self, run_dir):
        return f"{run_dir}/show_graph.sh"

    def rollout_command(self, run_dir, mode):
        return f"rollout --task {run_dir}/task.json"

    def workers_note(self):
        return ""


def task(profile: str) -> dict:
    t = {"id": "t", "goal": "Do it.", "language_description": "Put the pod in.",
         "environment": {"cameras": ["cam"]},
         "evaluation": {"acceptance_success_rate": 0.98, "comparator": ">=", "development_episode_budget": 100,
                        "splits": {"development": {"horizon": 400, "num_trials": 200, "seed_start": 7000000},
                                   "final": {"horizon": 400, "num_trials": 500, "seed_start": 7100000}}}}
    profiles.configure_task_profile(t, profile, [])
    return t


@pytest.mark.parametrize("profile", ["vision", "hybrid", "privileged"])
@pytest.mark.parametrize("measured", [None, MEASURED])
def test_graph_prompt_has_the_five_parts(profile, measured, tmp_path: Path):
    text = prompt.build_prompt(task(profile), "graph", run_dir=tmp_path, schema={"k": 1}, briefing_text=None,
                               skill_inline="Skills: `a`.", backend=Backend(), measured=measured,
                               reference_files=["task.json", "tools.md"])
    positions = [text.index(s) for s in SECTIONS]
    text = " ".join(text.split())                                    # prose is re-wrapped
    assert positions == sorted(positions)
    assert "{{" not in text and "```json" not in text            # no inline task JSON or schema
    assert "7000000-7000199" in text and "7100000-7100499" in text and ">= 98%" in text
    assert "`tools.md`" in text and "Runtime note." in text
    if measured:
        assert "lid shut" in text and "Sidecars are checkpoints" in text and "`robot.solve_ik`" in text
    if profile == "vision":
        assert "must originate from camera observations" in text
    if profile == "hybrid":
        assert profiles.HYBRID_NOTE in text


def test_tools_reference_holds_the_contract():
    text = prompt.tools_reference(MEASURED, {"profile": "hybrid", "forbidden_runtime_rule": "no writes",
                                             "allowed_sim_tools": ["sim.get_object_pose"]})
    assert "| `robot.solve_ik` | not configured |" in text and "poses are in the robot-base frame" in text
    assert "no writes" in text and "`sim.get_object_pose`" in text
