# arise

What a GaP program needs beyond the public [Graph-as-Policy (GaP)](https://graph-robots.github.io/gap/) runtime,
which this repository installs as a pinned dependency (`pyproject.toml`). GaP provides the graph format, the executor,
the builder, verification checkpoints and the robosuite connector; this package connects
it to each benchmark and to the authoring agent.

```
backends/         one per simulator family: how an episode is built, which tools a graph sees, how success is read
  base.py           the backend interface and load_backend (a task's environment.adapter = "module:Class")
  robosuite/        robomimic, MimicGen and LIBERO tasks on robosuite (in process)
  robotwin/         RoboTwin 2.0 (out of process, under RoboTwin's interpreter; rt_common.py loads the task)
  aloha/            ALOHA sim insertion on the ACT repository's simulator (sims/aloha_sim)
  maniskill/        ManiSkill3 LiftPegUpright (robosuite_shim/ supplies two numpy helpers GaP's servo imports)
  yamlab/           SimScale Put Pot on Cooktop (Isaac Sim; yam_env.py builds the evaluation env)
tasks/            task files per benchmark: environment, cameras, success, splits, tool profile
profiles.py       the program's tool surface (cameras and proprioception), its static check, skill registry views
privileged_spec.py, privileged.py   read-only simulator tools the backends share (not available to programs)
spec.py           task-file loading (task_path resolves names relative to tasks/)
rollout.py        run a graph on development or held-out scenes:  python -m arise.rollout --help
workspace.py      build an authoring workspace (used by scripts/write.py)
prompt.py, prompts/   the authoring prompt (graph.md) and how it is filled; briefing.py renders measured simulator facts
evidence.py, graph_report.py, episodes.py   per-step evidence, per-node trace summaries, episode pools
perturb/          perception-error presets for camera programs
site.py           machine-specific settings (all optional; copy site.example.toml to site.toml at the repository root)
```

## Scripts

`scripts/write.py --list` lists the tasks, `--dry-run` prints what would run, `--build-only` writes the workspace
without starting the agent (`bash tools/drive_agent.sh WORKSPACE` then runs it headless), and `scripts/status.py
WORKSPACE` prints where a workspace stands and the next command. Each simulator is installed by `setup/<benchmark>.sh`
at the repository root. Machine paths are optional and go in `site.toml` (copy `site.example.toml`).

## What a program sees

A program sees only the calibrated RGB-D cameras, proprioception and the `robot.*` / `motion.*` tools (the
`vision` profile of `profiles.py`). Privileged simulator state is available in the development reports for
debugging; the program itself sees only cameras and proprioception. The reports carry it per trial (`initial`,
`final`, the last steps of failed trials under `trace`), per node (`graph.trace_summary` boundaries) and per step
(`steps.jsonl` beside each GaP trace); `debug_state_schema.json` in the workspace describes it.

The static check (`./validate.sh`, and the preflight before every rollout) refuses a program that names a `sim.*`
tool, calls `ctx.tool` with a computed name, imports a simulator, this harness or interpreter introspection (`gc`,
`inspect`, `ctypes`), or uses a private attribute (`ctx._tool_registry`, `fn.__self__`). The connector has no
`sim.*` tools, a call-time guard refuses them, and the trace audit fails an episode that called one.

## Skills

The repository ships no skill registry; name registries in `site.toml` (`[skills] vision`) or
`$GAP_SKILL_REGISTRIES`, e.g. a clone of [open-robot-skills](https://github.com/graph-robots/open-robot-skills).
They load as views (symlinks under `skill_views/` next to the runs folder; the sources are not modified) without the
bundles that need the cuRobo planner (`grasping-short-axis`, `grasping-with-planner`, `registering-held-objects`).
