"""scripts/write.py and scripts/status.py: dry runs for every task, the status stages, and one real workspace build."""

import importlib.util
import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import write  # noqa: E402


def run(*args, env=None):
    done = subprocess.run([sys.executable, *args], cwd=ROOT, capture_output=True, text=True,
                          env={**os.environ, **(env or {})})
    return done.returncode, done.stdout + done.stderr


def test_every_task_file_loads_and_names_an_adapter():
    from arise.spec import load_task_spec, task_path

    names = write.task_names()
    assert len(names) >= 20
    for name in names:
        task = load_task_spec(task_path(f"{name}.json"))
        assert task["environment"]["adapter"].startswith("arise.backends."), name


@pytest.mark.parametrize("name", write.task_names())
def test_dry_run_every_task(name, tmp_path):
    code, out = run("scripts/write.py", "--task", name, "--out", str(tmp_path / "ws"), "--dry-run")
    assert code == 0, out
    assert f"build_workspace('{name}.json'" in out and "claude" in out and "prompt.md" in out
    assert not (tmp_path / "ws").exists()


def test_settings_map_to_tasks(tmp_path):
    for setting, name in write.SETTINGS.items():
        if "{k}" in name:
            assert write.setting_task(setting, "0" if "libero" in setting else "click_bell").endswith(".json")
        else:
            assert (write.TASKS_DIR / name).is_file(), setting
    code, out = run("scripts/write.py", "--setting", "libero_long_smolvla", "--out", str(tmp_path / "ws"), "--dry-run")
    assert code != 0 and "--task-index" in out
    code, out = run("scripts/write.py", "--setting", "adroit_door_act", "--out", str(tmp_path / "ws"), "--dry-run")
    assert code != 0 and "Agentic Data Curation" in out
    assert write.resolve_task("mg1_coffee_d1") == "mimicgen/mg1_coffee_d1.json"


def _workspace(tmp_path, **files):
    ws = tmp_path / "ws"
    ws.mkdir()
    task = {"id": "mg1_coffee_d1", "graph_profile": {"name": "hybrid"},
            "evaluation": {"budget_ledger": str(tmp_path / "budget.json"), "development_episode_budget": 3000}}
    (ws / "task.json").write_text(json.dumps(task))
    (ws / "manifest.json").write_text("{}")
    for name, value in files.items():
        path = ws / name.replace("__", "/")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(value if isinstance(value, str) else json.dumps(value))
    return ws


def test_status_stages(tmp_path):
    code, out = run("scripts/status.py", str(tmp_path / "missing"))
    assert "not built" in out and "scripts/write.py --task" in out

    ws = _workspace(tmp_path)
    code, out = run("scripts/status.py", str(ws))
    assert "stage: built" in out and "drive_agent.sh" in out

    (ws / "agent.jsonl").write_text("")
    (ws / "workflow").mkdir()
    (ws / "workflow" / "workflow.json").write_text("{}")
    code, out = run("scripts/status.py", str(ws))
    assert "without a held-out run" in out and "rollout_final.sh" in out

    (ws / "final.json").write_text(json.dumps({"num_trials": 500, "num_success": 490, "success_rate": 0.98}))
    code, out = run("scripts/status.py", str(ws))
    assert "490/500 held-out" in out and "accepted" in out and "not accepted" not in out

    (ws / "final.json").write_text(json.dumps({"num_trials": 500, "num_success": 450, "success_rate": 0.90}))
    code, out = run("scripts/status.py", str(ws))
    assert "not accepted" in out and "--task mimicgen/mg1_coffee_d1 --out" in out


NEEDS_MIMICGEN = pytest.mark.skipif(
    not (importlib.util.find_spec("robosuite") and importlib.util.find_spec("mimicgen") and importlib.util.find_spec("gap")),
    reason="needs robosuite, MimicGen and GaP")
#: Building a vision workspace renders the cameras (EGL on a GPU); opt in with ARISE_RENDER_TESTS=1.
NEEDS_RENDER = pytest.mark.skipif(os.environ.get("ARISE_RENDER_TESTS") != "1",
                                  reason="renders cameras; set ARISE_RENDER_TESTS=1 on a machine with a GPU")


def _check_workspace(ws, profile):
    for name in ("prompt.md", "task.json", "manifest.json", "rollout_dev.sh", "rollout_final.sh", "validate.sh",
                 "show_graph.sh"):
        assert (ws / name).exists(), name
    assert "-m arise.rollout" in (ws / "rollout_final.sh").read_text()
    assert json.loads((ws / "task.json").read_text())["graph_profile"]["name"] == profile
    code, out = run("scripts/status.py", str(ws))
    assert "stage: built" in out


def test_write_offers_vision_only(tmp_path):
    code, out = run("scripts/write.py", "--help")
    assert code == 0 and "--profile" not in out
    code, out = run("scripts/write.py", "--task", "mimicgen/mg1_coffee_d1", "--out", str(tmp_path / "ws"), "--dry-run")
    assert code == 0 and "profile='vision'" in out and not (tmp_path / "ws").exists()


@NEEDS_MIMICGEN
def test_build_workspace_smoke(tmp_path, monkeypatch):
    """The workspace builder on a real MimicGen Coffee task, on the CPU: no briefing, and the internal
    profile that renders nothing (a vision workspace renders its cameras; see the next test)."""
    from arise.workspace import build_workspace
    from arise.spec import task_path

    monkeypatch.setenv("GAP_RUNS", str(tmp_path / "runs"))
    ws = tmp_path / "ws"
    build_workspace(task_path("mimicgen/mg1_coffee_d1.json"), ws, mode="graph", profile="privileged",
                    briefing_seeds=0, isolate=False)
    _check_workspace(ws, "privileged")


@NEEDS_MIMICGEN
@NEEDS_RENDER
def test_build_only_vision(tmp_path):
    """scripts/write.py --build-only: a real vision workspace for MimicGen Coffee, without the briefing."""
    ws = tmp_path / "ws"
    code, out = run("scripts/write.py", "--task", "mimicgen/mg1_coffee_d1", "--out", str(ws), "--build-only",
                    "--briefing-seeds", "0", env={"GAP_RUNS": str(tmp_path / "runs")})
    assert code == 0, out
    _check_workspace(ws, "vision")
    assert (ws / ".claude/settings.json").exists() and (ws / "debug_state_schema.json").exists()
