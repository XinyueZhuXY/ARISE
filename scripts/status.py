#!/usr/bin/env python3
"""Where an authoring workspace stands, and the exact next command.

    python scripts/status.py WORKSPACE

Reads only files (and which processes run inside the workspace), so an agent can call it at any time. Stages:
not built -> built (agent not started) -> authoring (agent running) -> ended without a held-out run ->
held-out run done (accepted at >= 97% held-out success, otherwise not accepted).
"""
from __future__ import annotations

import argparse
import json
import os
import shlex
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ACCEPT = 0.97


def load(path: Path) -> dict | None:
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def processes_in(ws: Path) -> list[int]:
    """Process ids whose working directory is the workspace (the agent, its rollouts)."""
    found = []
    for entry in Path("/proc").glob("[0-9]*"):
        try:
            if Path(os.readlink(entry / "cwd")) == ws and int(entry.name) != os.getpid():
                found.append(int(entry.name))
        except OSError:
            continue
    return found


def driver_running(control: Path) -> bool:
    log = control / "driver.log"
    if not log.is_file():
        return False
    lines = log.read_text().strip().splitlines()
    return bool(lines) and "driver exit" not in lines[-1]


def task_name(task_id: str) -> str:
    """The --task name of a task id (the file under arise/tasks/ with that id), else a placeholder."""
    tasks = ROOT / "arise" / "tasks"
    for path in sorted(tasks.glob("*/*.json")):
        if (load(path) or {}).get("id") == task_id:
            return str(path.relative_to(tasks).with_suffix(""))
    return "<task>"


def rate(report: dict) -> tuple[int, int, float]:
    n = int(report.get("num_trials", 0))
    k = int(report.get("num_success", 0))
    return k, n, float(report.get("success_rate", k / n if n else 0.0))


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("workspace", type=Path)
    a = p.parse_args()
    ws = a.workspace.resolve()
    q = shlex.quote(str(ws))
    control = ws.parent / f"{ws.name}.control"      # tools/drive_agent.sh's default control folder
    write = f"{sys.executable} scripts/write.py"

    if not ws.exists():
        print(f"stage: not built ({ws} does not exist)")
        print(f"next: {write} --task <task> --out {q}   (tasks: {write} --list)")
        return 0
    task = load(ws / "task.json")
    if task is None or not (ws / "manifest.json").is_file():
        print(f"stage: unknown ({ws} has no task.json / manifest.json, so it is not a workspace built by scripts/write.py)")
        print(f"next: {write} --task <task> --out <a new folder>")
        return 1
    profile = (task.get("graph_profile") or {}).get("name", "privileged")
    print(f"task: {task['id']} (profile {profile})")
    again = f"{write} --task {task_name(task['id'])} --out <a new folder>"
    ledger = load(Path(task["evaluation"].get("budget_ledger", ""))) or {}
    budget = ledger.get("development_episode_budget", task["evaluation"].get("development_episode_budget"))
    print(f"development episodes spent: {ledger.get('spent', 0)}/{budget}")
    dev = load(ws / "development.json")
    if dev:
        k, n, r = rate(dev)
        print(f"last development run: {k}/{n} ({100 * r:.1f}%)")

    final = load(ws / "final.json")
    if final:
        k, n, r = rate(final)
        verdict = "accepted" if r >= ACCEPT else f"not accepted (below {100 * ACCEPT:.0f}%)"
        print(f"stage: held-out run done, {k}/{n} held-out scenes ({100 * r:.1f}%), {verdict}")
        if r >= ACCEPT:
            print(f"next: the program is {ws / 'workflow'}. To train a policy from it, see Agentic Data Curation "
                  "(optional; copy it to privileged_code/<setting>/initial/workflow/ there)")
        else:
            print(f"next: {again}   (the held-out split runs once per workspace)")
        return 0

    running = processes_in(ws)
    if running and (ws / "final_partial").is_dir() and not driver_running(control):
        print(f"stage: held-out run in progress (processes {running})")
        print("next: wait for final.json, then run this again")
        return 0
    if running or driver_running(control):
        print(f"stage: authoring (agent running; processes {running or 'via tools/drive_agent.sh'})")
        log = control / "driver.log" if control.is_dir() else ws / "agent.jsonl"
        print(f"next: wait; follow progress with: tail -f {shlex.quote(str(log))}" if log.exists() else "next: wait")
        if control.is_dir():
            print(f"      stop: echo DONE > {q}/STATE   (message the agent: echo '...' > {shlex.quote(str(control))}/NOTE)")
        return 0
    started = (ws / "agent.jsonl").exists() or control.is_dir()
    has_graph = (ws / "workflow" / "workflow.json").is_file()
    if not started:
        print("stage: built (agent not started)")
        print(f"next: bash {shlex.quote(str(ROOT / 'tools' / 'drive_agent.sh'))} {q}   (or run the agent in the foreground: {write} --task {task_name(task['id'])} --out <a new folder>)")
        return 0
    if has_graph:
        print("stage: agent ended without a held-out run (workflow/ exists, no final.json)")
        print(f"next: (cd {q} && ./validate.sh && ./rollout_final.sh)   # the held-out split, once")
    else:
        print("stage: agent ended without writing workflow/workflow.json")
        print(f"next: {again}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
