# Instructions for coding agents

### 📦 What this repo is

ARISE (AR Iterative Self-Improvement Harness) is a harness in which a coding agent writes a program for a simulated
robot task. `scripts/write.py` builds an isolated workspace for the task and runs an authoring agent in it. That agent
writes a Graph-as-Policy (GaP) program in `WORKSPACE/workflow/` that sees only the calibrated RGB-D cameras and
proprioception, checks it on development scenes (`./rollout_dev.sh`, `./validate.sh`, `./show_graph.sh`)
and runs it once on the held-out scenes (`./rollout_final.sh`, which writes `WORKSPACE/final.json`). The program is
accepted at ≥97% held-out success.

- `arise/`: the package (backends per simulator, task files in `arise/tasks/<benchmark>/`, the authoring prompt in
  `arise/prompts/graph.md`, `python -m arise.rollout --help`); details in `arise/README.md`
- `scripts/write.py`: build a workspace and run the agent; `scripts/status.py`: where a workspace stands, next command
- `tools/drive_agent.sh`: run the authoring agent headless, turn by turn, until it writes `DONE` into `STATE`
- `setup/`: one install script per benchmark (`envs/<benchmark>`, `envs/<benchmark>.env`)
- `site.example.toml`: optional machine settings (copy to `site.toml`); `tests/`: `pytest`

### 🧭 Common requests

Run everything from the repository root. Each task's folder in `arise/tasks/` names its benchmark and setup script
(`mimicgen/mg1_coffee_d1` → `setup/mimicgen.sh`; *MimicGen Coffee* is `mimicgen/mg1_coffee_d1`, the README's task
table maps the other names). `$PY` is set by `source envs/<benchmark>.env` (it is `envs/<benchmark>/bin/python`);
`--help` on each script lists every option.

| Request | Commands |
|---|---|
| "Set up this repository" | `bash setup/<benchmark>.sh` (once; installs the simulator and ARISE into `envs/<benchmark>`), then `source envs/<benchmark>.env`. Needs uv, git, an NVIDIA GPU and the `claude` CLI |
| "Write a graph for task X" | `$PY scripts/write.py --task X --out work/NAME --dry-run` first, then without `--dry-run` (builds the workspace and runs the agent in the foreground) |
| "Check it" / "Where does it stand?" | `$PY scripts/status.py work/NAME` prints the stage (built, authoring, ended, held-out result) and the exact next command |
| "What is the result?" | `work/NAME/final.json` (held-out success; accepted at ≥97%); the program is `work/NAME/workflow/` |
| Check a graph by hand | inside the workspace, `./validate.sh` (static, no episode), `./show_graph.sh`, `./rollout_dev.sh 10` (development scenes); `./rollout_final.sh` once for the held-out result |
| "List the tasks" | `$PY scripts/write.py --list` (task names and Agentic Data Curation setting ids; `--setting ID [--task-index K]` also works) |
| "Run it headless" | `$PY scripts/write.py --task X --out work/NAME --build-only`, then `bash tools/drive_agent.sh work/NAME` (env `HOURS`, `MAX_TURNS`, `MODEL`, `CLAUDE_BIN`) |
| Build without the simulator briefing | add `--briefing-seeds 0` (faster; the agent gets no measured facts) |

Report to the user the held-out success and whether it is accepted (from `status.py`) and the workspace path.

### 🛑 Monitoring and stopping a run

- Progress: `$PY scripts/status.py work/NAME`; the headless driver's log is `work/NAME.control/driver.log`, the agent's
  transcript `work/NAME/agent.jsonl` (from `scripts/write.py`) or `work/NAME.control/turn_*.jsonl` (from the driver).
- Message the agent on its next turn: `echo '...' > work/NAME.control/NOTE` (driver only).
- Stop the agent: `echo DONE > work/NAME/STATE` (the driver stops after the current turn); stop a `scripts/write.py`
  run with Ctrl-C or by killing its `claude` process.

### ✅ Rules for agents

- Run `--dry-run` first and read each script's `--help` before using options.
- Report held-out success (`final.json`) as the result, never development success.
- The held-out split runs once per workspace; to try again, build a new workspace (`--out` must not exist).
- Never edit `arise/tasks/`, a workspace's `task.json`, or the evaluator to change a result.
- Building a workspace and every rollout render the cameras, so they need a GPU (or a software OpenGL). Use one idle
  GPU unless the user says otherwise.
- Tell the user before long runs (the agent works for up to `--max-turns` / `HOURS`). Don't quote hardware time estimates.

### 📖 Terms

- **Program**: the GaP program in `workflow/`. It sees only the calibrated RGB-D cameras, proprioception and the
  `robot.*` / `motion.*` tools; `./validate.sh` refuses any `sim.*` tool or other simulator access.
- **Debug state**: the simulator's privileged state in the development reports (`initial`, `final`, `trace`, node
  boundaries, `steps.jsonl`), for the agent's debugging only, never an input of the program.
- **Development** scenes are for the agent's own checks; **held-out** scenes (never "test") give the result.
