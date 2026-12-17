#!/usr/bin/env bash
# Set up SimScale Put Pot on Cooktop (yamlab/put_pot_on_cooktop): SimScale ec0455d on Isaac Sim 5.1.0 and Isaac Lab
# f4aa17f8, installed the way SimScale's install.sh does it (Python 3.11, torch 2.7.0+cu128, SimScale's LeRobot fork,
# isaacsim[all,extscache] from pypi.nvidia.com, Isaac Lab --install none), in a micromamba prefix (no root needed).
# Isaac Sim is NVIDIA software under its own license (OMNI_KIT_ACCEPT_EULA=YES accepts it). System libraries Isaac
# needs and many hosts lack (libOpenGL.so.0, libGLU.so.1, libhidapi) are unpacked from the Ubuntu packages into
# envs/yamlab_syslibs. Scene assets: HF simscale-agentic/simscale-datasets @ fd4f9ac, tasks_data/PutPotOnCooktop/objects. With ISAAC_PYTHON
# set to an existing Isaac Sim 5.1.0 interpreter, only SimScale and ARISE are installed into it. Needs an RTX-class
# GPU and about 30 GB of disk. Creates envs/yamlab and envs/yamlab.env.
#   bash setup/yamlab.sh
source "$(dirname "$0")/_common.sh"
export OMNI_KIT_ACCEPT_EULA=YES ACCEPT_EULA=Y PYTHONNOUSERSITE=1
pin_checkout https://github.com/ARISE-Initiative/simscale.git ec0455d "$SRC/yamlab"
LIBS=$ENVS/yamlab_syslibs
if [ ! -e "$LIBS/libGLU.so.1" ]; then
  mkdir -p "$LIBS/deb" && (cd "$LIBS/deb" && apt-get download libopengl0 libglu1-mesa libhidapi-hidraw0 libhidapi-libusb0)
  for d in "$LIBS"/deb/*.deb; do dpkg -x "$d" "$LIBS/x"; done
  cp -a "$LIBS"/x/usr/lib/x86_64-linux-gnu/*.so* "$LIBS/"
fi
if [ -z "${ISAAC_PYTHON:-}" ]; then
  P=$ENVS/yamlab
  export MAMBA_ROOT_PREFIX=$ENVS/.mamba
  MM=$ENVS/.mamba/bin/micromamba
  if [ ! -x "$MM" ]; then
    mkdir -p "$ENVS/.mamba"
    curl -sL https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xj -C "$ENVS/.mamba" bin/micromamba
  fi
  [ -x "$P/bin/python" ] || "$MM" create -q -y -p "$P" -c conda-forge python=3.11 pip ffmpeg x264 \
    "libgcc-ng>=12.3" "libstdcxx-ng>=12.3" cmake make git-lfs
  unset VIRTUAL_ENV
  export PATH=$P/bin:$PATH CONDA_PREFIX=$P
  ISAAC_PYTHON=$P/bin/python
  PRELOAD="export LD_PRELOAD=$P/lib/libstdc++.so.6"   # conda's libicu needs a newer libstdc++ than older hosts have
  PIP="$ISAAC_PYTHON -m pip"
  $PIP install -q torch==2.7.0 torchvision==0.22.0 --index-url https://download.pytorch.org/whl/cu128
  [ -d "$SRC/yamlab/deps/lerobot" ] || GIT_LFS_SKIP_SMUDGE=1 git clone -q https://github.com/RogerDAI1217/lerobot.git \
    "$SRC/yamlab/deps/lerobot"
  (cd "$SRC/yamlab/deps/lerobot" && git checkout -q 67031e9 && $PIP install -q -e .)
  $PIP install -q "isaacsim[all,extscache]==5.1.0" --extra-index-url https://pypi.nvidia.com
  [ -d "$SRC/yamlab/deps/IsaacLab" ] || git clone -q https://github.com/isaac-sim/IsaacLab.git "$SRC/yamlab/deps/IsaacLab"
  (cd "$SRC/yamlab/deps/IsaacLab" && git checkout -q f4aa17f87e2e5db5484f0b5974918573e8918ce2 &&
     echo Yes | TERM=xterm ./isaaclab.sh --install none)
  (cd "$SRC/yamlab/joylo" && $PIP install -q -e .)
  $PIP install -q coacd pymeshlab usd-core open3d portal
else
  PRELOAD=""
  PIP="$ISAAC_PYTHON -m pip"
fi
$PIP install -q -e "$SRC/yamlab" -e "$REPO[test]"
install_skills
$PIP install -q datasets==3.6.0 pandas==2.2.3 pyarrow==18.1.0   # the versions SimScale's LeRobot fork runs with (numpy 1.26)
"$ISAAC_PYTHON" - "$SRC/yamlab_datasets" <<'PY'   # retried: anonymous Hugging Face downloads are rate limited
import sys, time
from huggingface_hub import snapshot_download
# pinned to a revision that has the pot_033 and cooktop_033 scene assets
REPO, REV = "simscale-agentic/simscale-datasets", "fd4f9ace90b0ff6ec3218d1e4d3ad09ea12a1efc"
parts = [f"tasks_data/PutPotOnCooktop/objects/{a}/*" for a in ("Pot/pot_033", "Cooktop/cooktop_033")]
for attempt in range(30):
    try:
        print(snapshot_download(REPO, repo_type="dataset", revision=REV, local_dir=sys.argv[1],
                                allow_patterns=parts, max_workers=4))
        break
    except Exception as e:
        if any(code in str(e) for code in ("401", "403", "404")):
            sys.exit(f"{REPO}@{REV}: {str(e)[:200]}")
        print(f"download attempt {attempt + 1}: {str(e)[:200]}; retrying in 2 minutes", flush=True)
        time.sleep(120)
else:
    sys.exit(f"could not download {REPO}; set HF_TOKEN or run this script again later")
PY
write_env yamlab "$ISAAC_PYTHON" \
  "export PATH=$(dirname "$ISAAC_PYTHON"):\$PATH OMNI_KIT_ACCEPT_EULA=YES ACCEPT_EULA=Y PYTHONNOUSERSITE=1" \
  "export LD_LIBRARY_PATH=$LIBS:\${LD_LIBRARY_PATH:-}" \
  "$PRELOAD" \
  "export YAMLAB_DATA=$SRC/yamlab_datasets/tasks_data/PutPotOnCooktop"
done_msg yamlab yamlab/put_pot_on_cooktop
