#!/usr/bin/env python3
"""Write a GaP program for a task with a coding agent.

    python scripts/write.py --task NAME --out WORKSPACE [--briefing-seeds 64]
                            [--model MODEL] [--max-turns N] [--build-only] [--dry-run]
    python scripts/write.py --setting ID [--task-index K] --out WORKSPACE ...   # Agentic Data Curation setting ids
    python scripts/write.py --list                                               # every task and setting

Builds an isolated agent workspace for the task (arise.workspace: the authoring prompt arise/prompts/graph.md filled
with the task, the measured simulator briefing, the vision tool surface, the skill catalog and the
helper scripts rollout_dev.sh / rollout_final.sh / validate.sh / show_graph.sh), then runs the coding agent in it with
the Claude Code CLI (`claude -p`, the prompt in WORKSPACE/prompt.md). The agent writes WORKSPACE/workflow/
(workflow.json + scripts/) and checks it on development scenes with ./rollout_dev.sh. The program sees only the
calibrated RGB-D cameras, proprioception and the robot.* / motion.* tools; the development reports also carry the
simulator's privileged state, for debugging only. The program is accepted when it
succeeds on at least 97% of the held-out scenes (./rollout_final.sh, run once, writes WORKSPACE/final.json).

--build-only writes the workspace and stops (run the agent yourself, e.g. tools/drive_agent.sh WORKSPACE);
--dry-run prints what would run and writes nothing. Building the workspace needs the task's simulator (the briefing
measures it; --briefing-seeds 0 skips the measurement). `python scripts/status.py WORKSPACE` prints where a workspace
stands and the next command.
"""
from __future__ import annotations

import argparse
import os
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

TASKS_DIR = ROOT / "arise" / "tasks"
ACCEPT = 0.97   # held-out success at which a workspace's program is accepted
PROFILE = "vision"   # programs see the calibrated RGB-D cameras and proprioception only

# Agentic Data Curation setting -> task file under arise/tasks/ ("{k}" = --task-index for multi-task settings)
SETTINGS = {
    "robomimic_square_bcrnn": "robomimic/square.json",
    "mimicgen_three_piece_assembly_bctransformer": "mimicgen/mg1_three_piece_assembly_d1.json",
    "mimicgen_kitchen_dp": "mimicgen/mg1_kitchen_d1.json",
    "mimicgen_coffee_act": "mimicgen/mg1_coffee_d1.json",
    "robotwin_pick_dual_bottles_dp": "robotwin/pick_dual_bottles.json",
    "robotwin_5task_pi05": "robotwin/{k}.json",
    "aloha_insertion_act": "aloha/act_insertion.json",
    "maniskill_lift_peg_upright_act": "maniskill/lift_peg_upright.json",
    "yamlab_put_pot_on_cooktop_dp": "yamlab/put_pot_on_cooktop.json",
    "libero_long_smolvla": "libero/libero10_t{k}.json",
}
ROBOTWIN_5 = ("click_bell", "turn_switch", "move_can_pot", "pick_dual_bottles", "blocks_ranking_size")
# settings whose initial code is written elsewhere: (where, why)
ELSEWHERE = {
    **{s: "Agentic Data Curation's scripts/write_initial_code.py" for s in (
        "dexmimicgen_pouring_act", "dexmimicgen_drawer_cleanup_act", "adroit_door_act",
        "robocasa_pnp_counter_to_sink_act", "robocasa_potato_microwave_act")},
    **{s: "RoboSimStudio's own GaP harness" for s in (
        "vabar_scissor_hanging_act", "robosimstudio_insert_plate_act", "robosimstudio_tape_in_drawer_act")},
}


def task_names() -> list[str]:
    """Every task file, as `<benchmark>/<file stem>` (what --task takes)."""
    return sorted(str(p.relative_to(TASKS_DIR).with_suffix("")) for p in TASKS_DIR.glob("*/*.json"))


def resolve_task(name: str) -> str:
    """--task NAME -> the task file relative to arise/tasks/ (or an absolute path to any task file)."""
    path = Path(name)
    if path.suffix == ".json" and path.is_file():
        return str(path.resolve())
    rel = name if name.endswith(".json") else f"{name}.json"
    if (TASKS_DIR / rel).is_file():
        return rel
    matches = [t for t in task_names() if t.split("/")[-1] == name]
    if len(matches) == 1:
        return f"{matches[0]}.json"
    hint = f" (one of: {', '.join(matches)})" if matches else " (see --list)"
    raise SystemExit(f"unknown task {name!r}{hint}")


def setting_task(setting: str, index: str | None) -> str:
    if setting in ELSEWHERE:
        raise SystemExit(f"{setting}: its initial code is written in {ELSEWHERE[setting]}, not here")
    name = SETTINGS[setting]
    if "{k}" not in name:
        return name
    if index is None:
        choices = ", ".join(ROBOTWIN_5) if setting == "robotwin_5task_pi05" else "0..9"
        raise SystemExit(f"{setting} is multi-task: give --task-index ({choices})")
    if setting == "libero_long_smolvla" and index not in [str(k) for k in range(10)]:
        raise SystemExit(f"--task-index for {setting}: 0..9")
    if setting == "robotwin_5task_pi05" and index not in ROBOTWIN_5:
        raise SystemExit(f"--task-index for {setting}: one of {', '.join(ROBOTWIN_5)}")
    return name.format(k=index)


def agent_command(ws: Path, model: str, max_turns: int) -> list[str]:
    claude = os.environ.get("CLAUDE_BIN", "claude")
    return [claude, "-p", f"Read {ws / 'prompt.md'} and do the task it describes. Work only inside {ws}.",
            "--model", model, "--max-turns", str(max_turns), "--output-format", "stream-json", "--verbose",
            "--permission-mode", "bypassPermissions"]   # the workspace deny rules still apply


def print_list() -> None:
    print("tasks (--task):")
    for name in task_names():
        print(f"  {name}")
    print("Agentic Data Curation settings (--setting):")
    for setting, name in sorted(SETTINGS.items()):
        print(f"  {setting:46s} {name}")
    for setting, where in sorted(ELSEWHERE.items()):
        print(f"  {setting:46s} (written in {where})")


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    which = p.add_mutually_exclusive_group()
    which.add_argument("--task", help="task under arise/tasks/, e.g. mimicgen/mg1_coffee_d1 (or a task file path)")
    which.add_argument("--setting", choices=sorted(set(SETTINGS) | set(ELSEWHERE)),
                       help="an Agentic Data Curation setting id")
    which.add_argument("--list", action="store_true", help="list the tasks and settings, then exit")
    p.add_argument("--out", type=Path, help="workspace folder (must not exist)")
    p.add_argument("--task-index", help="multi-task settings: LIBERO-Long task 0..9 or the RoboTwin task name")
    p.add_argument("--briefing-seeds", type=int, default=64, help="reset samples for the measured briefing (0: none)")
    p.add_argument("--model", default=os.environ.get("MODEL", "claude-opus-5-5"))
    p.add_argument("--max-turns", type=int, default=400)
    p.add_argument("--build-only", action="store_true", help="write the workspace, do not start the agent")
    p.add_argument("--dry-run", action="store_true", help="print what would run; write nothing")
    a = p.parse_args()
    if a.list:
        print_list()
        return 0
    if not (a.task or a.setting):
        p.error("give --task NAME (or --setting ID); --list shows them")
    if a.out is None:
        p.error("--out WORKSPACE is required")
    task = resolve_task(a.task) if a.task else setting_task(a.setting, a.task_index)
    profile = PROFILE
    ws = a.out.resolve()
    build = (f"arise.workspace.build_workspace({task!r}, {str(ws)!r}, mode='graph', profile={profile!r}, "
             f"briefing_seeds={a.briefing_seeds}); arise.isolation.write_settings({str(ws)!r})")
    cmd = agent_command(ws, a.model, a.max_turns)
    print(f"+ build workspace: {build}")
    if not a.build_only:
        print(f"+ (cd {shlex.quote(str(ws))} && {shlex.join(cmd)} > {shlex.quote(str(ws / 'agent.jsonl'))})")
    if a.dry_run:
        return 0
    if ws.exists():
        raise SystemExit(f"{ws} exists: choose a new --out")
    from arise import isolation
    from arise.spec import task_path
    from arise.workspace import build_workspace
    build_workspace(task_path(task), ws, mode="graph", profile=profile, briefing_seeds=a.briefing_seeds,
                    isolate=False)
    print(f"wrote workspace {ws} (isolation rules: {isolation.write_settings(ws)})")
    if a.build_only:
        print(f"next: {shlex.quote(sys.executable)} scripts/status.py {shlex.quote(str(ws))}")
        return 0
    if shutil.which(cmd[0]) is None:
        raise SystemExit(f"{cmd[0]} not found: install the Claude Code CLI or set CLAUDE_BIN")
    with open(ws / "agent.jsonl", "w") as log:
        code = subprocess.call(cmd, cwd=ws, stdout=log, stderr=subprocess.STDOUT)
    print(f"agent finished (exit {code}); the program is {ws / 'workflow'}; transcript {ws / 'agent.jsonl'}")
    print(f"next: {shlex.quote(sys.executable)} scripts/status.py {shlex.quote(str(ws))}")
    return code


if __name__ == "__main__":
    sys.exit(main())
