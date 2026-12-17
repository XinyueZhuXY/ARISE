#!/usr/bin/env bash
# Set up the ten LIBERO-Long tasks (libero/libero10_t0 ... libero10_t9): LIBERO 8f1084e on robosuite 1.4.0 and
# mujoco 3.8.1, Python 3.10. Creates envs/libero and envs/libero.env (sets LIBERO_ROOT).
#   bash setup/libero.sh
source "$(dirname "$0")/_common.sh"
mkvenv libero 3.10
pin_checkout https://github.com/Lifelong-Robot-Learning/LIBERO.git 8f1084e3132a39270c3a13ebe37270a43ece2a01 "$SRC/LIBERO"
uv pip install -q torch==2.5.1 mujoco==3.8.1 robosuite==1.4.0 bddl==1.0.1 termcolor easydict einops h5py scipy "numpy<2.3" \
  gym==0.25.2 future cloudpickle   # the parts of LIBERO's requirements.txt its environments import
uv pip install -q -e "$SRC/LIBERO"
# LIBERO's top-level libero/ is a namespace package that its setup.py does not install: put the checkout on the path
echo "$SRC/LIBERO" > "$(python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')/libero_checkout.pth"
install_arise
write_env libero "$ENVS/libero/bin/python" "export LIBERO_ROOT=$SRC/LIBERO"
done_msg libero libero/libero10_t0
