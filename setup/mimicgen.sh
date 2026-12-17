#!/usr/bin/env bash
# Set up MimicGen Coffee, Kitchen and Three Piece Assembly (mimicgen/mg1_*_d1): mimicgen 1.0.0 (c0fbff2) with the
# robosuite commit MimicGen's installation guide names (b9d8d3de, version 1.4.1), robosuite-task-zoo 74eab7f (Kitchen),
# mujoco 2.3.2, Python 3.10. Creates envs/mimicgen and envs/mimicgen.env.
#   bash setup/mimicgen.sh
source "$(dirname "$0")/_common.sh"
mkvenv mimicgen 3.10
uv pip install -q torch==2.5.1 "numpy<2.3" mujoco==2.3.2 h5py scipy
pin_checkout https://github.com/ARISE-Initiative/robosuite.git b9d8d3de5e3dfd1724f4a0e6555246c460407daa "$SRC/robosuite"
pin_checkout https://github.com/ARISE-Initiative/robosuite-task-zoo.git 74eab7f88214c21ca1ae8617c2b2f8d19718a9ed "$SRC/robosuite-task-zoo"
pin_checkout https://github.com/NVlabs/mimicgen.git c0fbff2 "$SRC/mimicgen"
uv pip install -q -e "$SRC/robosuite" -e "$SRC/mimicgen"
uv pip install -q --no-deps -e "$SRC/robosuite-task-zoo"   # its install_requires pin outdated packages (MimicGen guide)
install_arise
write_env mimicgen "$ENVS/mimicgen/bin/python"
done_msg mimicgen mimicgen/mg1_coffee_d1
