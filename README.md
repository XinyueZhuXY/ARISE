# ARISE Harness: AR Iterative Self-Improvement Harness

Part of the [Agentic Robotics Toolkit](https://github.com/ehehee/agentic-robotics-toolkit) and [Agentic Data Curation](https://github.com/YolandaXZhu/agentic-data-curation)

ARISE Harness (AR Iterative Self-Improvement Harness) is a harness in which a coding agent writes a vision-based code program for a simulated robot task and refines it until it succeeds at a high success rate on held-out scenes.

<p align="center">
  <a href="media/arise_harness_practice.mp4"><img src="media/arise_harness_practice.gif" alt="A robot arm repeatedly practising placing a square nut on a peg, next to a success-rate curve rising to 100%" width="75%"></a>
</p>

The robot practises *MimicGen Square* again and again until it succeeds reliably.

## 🚀 Quick start

**1. Hand it to your coding agent**

Open [Claude Code](https://docs.anthropic.com/en/docs/claude-code) (or any coding agent) in this repository and ask
```
Set up this repository and write a graph for MimicGen Coffee.
```
The agent follows [`AGENTS.md`](AGENTS.md). It installs the simulator, builds the workspace, runs the authoring agent and reports the held-out result.

**2. Or run it by hand**

```bash
bash setup/mimicgen.sh
envs/mimicgen/bin/python scripts/write.py --task mimicgen/mg1_coffee_d1 --out work/coffee
```

`envs/mimicgen/bin/python scripts/status.py work/coffee` prints where the run stands and the next command.

Needs Linux, an NVIDIA GPU, [uv](https://docs.astral.sh/uv/) and [Claude Code](https://docs.anthropic.com/en/docs/claude-code).

## ⚙️ How it works

- **Workspace.** The agent gets an isolated workspace with the task, a measured briefing of the simulator, the program's tools and a catalog of skills.
- **Vision-only program.** The program sees only the calibrated RGB-D cameras and proprioception; the static check refuses any simulator access.
- **Authoring.** The agent writes a [Graph-as-Policy](https://graph-robots.github.io/gap/) program in `workflow/` and iterates on development scenes with the GaP debug tools. Privileged simulator state is in the development reports, for debugging only.
- **Held-out check.** The program runs once on held-out scenes and is accepted at ≥97% success.

What a program sees, the debug reports and the package layout are in [`arise/README.md`](arise/README.md).

## 🧩 Tasks

| Benchmark | Tasks (`--task`) | Setup |
|---|---|---|
| robomimic | *robomimic Square* (`robomimic/square`) | `setup/robomimic.sh` |
| MimicGen | *MimicGen Coffee*, *MimicGen Kitchen*, *MimicGen Three Piece Assembly* (`mimicgen/mg1_*_d1`) | `setup/mimicgen.sh` |
| LIBERO | the ten *LIBERO-Long* tasks (`libero/libero10_t0` … `libero10_t9`) | `setup/libero.sh` |
| RoboTwin 2.0 | *RoboTwin Click Bell*, *RoboTwin Turn Switch*, *RoboTwin Move Can Pot*, *RoboTwin Pick Dual Bottles*, *RoboTwin Blocks Ranking Size* (`robotwin/*`) | `setup/robotwin.sh` |
| ALOHA sim | *ALOHA Insertion* (`aloha/act_insertion`) | `setup/aloha.sh` |
| ManiSkill3 | *ManiSkill LiftPegUpright* (`maniskill/lift_peg_upright`) | `setup/maniskill.sh` |
| SimScale | *SimScale Put Pot on Cooktop* (`yamlab/put_pot_on_cooktop`) | `setup/yamlab.sh` |

The *DexMimicGen*, *Adroit* and *RoboCasa* tasks are in Agentic Data Curation.

## 📄 License

MIT (see [`LICENSE`](LICENSE)). The simulators keep their own licenses.
