#!/usr/bin/env bash
# Set up robomimic Square (robomimic/square): robosuite 1.5.1 on mujoco 3.2.6, Python 3.10, the versions of the
# robomimic v1.5 datasets. Creates envs/robomimic and envs/robomimic.env.
#   bash setup/robomimic.sh
source "$(dirname "$0")/_common.sh"
mkvenv robomimic 3.10
uv pip install -q torch==2.5.1 numpy==1.26.4 mujoco==3.2.6 h5py scipy
uv pip install -q --no-deps robosuite==1.5.1
uv pip install -q numba pillow opencv-python-headless pynput termcolor   # robosuite's own dependencies
install_arise
write_env robomimic "$ENVS/robomimic/bin/python"
done_msg robomimic robomimic/square
