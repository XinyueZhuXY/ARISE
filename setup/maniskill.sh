#!/usr/bin/env bash
# Set up ManiSkill LiftPegUpright (maniskill/lift_peg_upright): mani-skill 3.0.0b15 (SAPIEN 3.0.0b1, CPU PhysX),
# Python 3.10. Creates envs/maniskill and envs/maniskill.env.
#   bash setup/maniskill.sh
source "$(dirname "$0")/_common.sh"
mkvenv maniskill 3.10
uv pip install -q mani-skill==3.0.0b15 sapien==3.0.0b1 numpy==1.26.4 torch==2.5.1 gymnasium==0.29.1 h5py scipy \
  setuptools==69.5.1   # sapien imports pkg_resources; torch 2.5.1 (CUDA 12.4 wheels) runs on drivers >= 550
install_arise
write_env maniskill "$ENVS/maniskill/bin/python"
done_msg maniskill maniskill/lift_peg_upright
