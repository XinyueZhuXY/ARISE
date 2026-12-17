#!/usr/bin/env bash
# Set up the five RoboTwin 2.0 tasks (robotwin/click_bell, turn_switch, move_can_pot, pick_dual_bottles,
# blocks_ranking_size): RoboTwin stable_2.0 @ 13c3c47 with the steps of its script/_install.sh (sapien 3.0.0b1,
# mplib 0.2.1 with RoboTwin's two edits, pytorch3d, CuRobo v0.7.8, torch 2.4.1+cu121) and the assets from its official
# downloader (about 16 GB). CuRobo and pytorch3d compile CUDA code, so the environment is a micromamba prefix with the
# CUDA 12.1 toolkit, gcc/g++ 12 and a Vulkan loader (no root needed). GPUs of compute capability 10.0 and above
# (Blackwell, e.g. RTX 5090), which CUDA 12.1 does not cover, get the CUDA 12.8 toolkit and torch 2.7.1+cu128 instead;
# everything else is the same. ROBOTWIN_ASSETS=DIR reuses an assets folder downloaded before.
# Creates envs/robotwin and envs/robotwin.env.
#   bash setup/robotwin.sh
source "$(dirname "$0")/_common.sh"
P=$ENVS/robotwin
export MAMBA_ROOT_PREFIX=$ENVS/.mamba
MM=$ENVS/.mamba/bin/micromamba
if [ ! -x "$MM" ]; then
  mkdir -p "$ENVS/.mamba"
  curl -sL https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xj -C "$ENVS/.mamba" bin/micromamba
fi
ARCH=$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null | head -1)
if [ "${ARCH%%.*}" -ge 10 ] 2>/dev/null; then
  CUDA=12.8.1 TORCH="torch==2.7.1 torchvision==0.22.1 --index-url https://download.pytorch.org/whl/cu128"
else
  CUDA=12.1.1 TORCH="torch==2.4.1 torchvision==0.19.1"
fi
[ -x "$P/bin/python" ] || "$MM" create -q -y -p "$P" -c nvidia/label/cuda-$CUDA -c conda-forge python=3.10 pip \
  cuda-nvcc cuda-cudart-dev cuda-libraries-dev cuda-cccl libvulkan-loader gcc_linux-64=12 gxx_linux-64=12
# the NVIDIA Vulkan driver manifest (its location differs between distributions)
ICD=""
for f in /usr/share/vulkan/icd.d/nvidia_icd.json /etc/vulkan/icd.d/nvidia_icd.json; do [ -n "$ICD" ] || [ ! -e "$f" ] || ICD=$f; done
write_env robotwin "$P/bin/python" \
  "export PATH=$P/bin:\$PATH CUDA_HOME=$P LD_LIBRARY_PATH=$P/lib:\${LD_LIBRARY_PATH:-}" \
  "export CPATH=$P/targets/x86_64-linux/include\${CPATH:+:\$CPATH}" \
  "export VK_ICD_FILENAMES=\${VK_ICD_FILENAMES:-${ICD:-/usr/share/vulkan/icd.d/nvidia_icd.json}}" \
  "export CC=$P/bin/x86_64-conda-linux-gnu-gcc CXX=$P/bin/x86_64-conda-linux-gnu-g++ CUDAHOSTCXX=$P/bin/x86_64-conda-linux-gnu-g++" \
  "export ROBOTWIN_ROOT=$SRC/RoboTwin TORCH_CUDA_ARCH_LIST=\${TORCH_CUDA_ARCH_LIST:-${ARCH:-8.9}}"
unset VIRTUAL_ENV
source "$ENVS/robotwin.env"
pin_checkout https://github.com/RoboTwin-Platform/RoboTwin.git 13c3c47ff4312dd62484bcd51be034af55c062d1 "$SRC/RoboTwin"
cd "$SRC/RoboTwin"
PIP="$P/bin/python -m pip"
# script/_install.sh, with torch, torchvision and pytorch3d pinned
$PIP install -q $TORCH
grep -v -E '^torch(vision)?([=<> ]|$)' script/requirements.txt > "$ENVS/robotwin.requirements.txt"
$PIP install -q -r "$ENVS/robotwin.requirements.txt"
$PIP install -q setuptools==69.5.1 opencv-python==4.10.0.84 opencv-python-headless==4.10.0.84
$PIP install -q --no-build-isolation \
  "git+https://github.com/facebookresearch/pytorch3d.git@75ebeeaea0908c5527e7b1e305fbc7681382db47"
SITE=$($P/bin/python -c "import sysconfig; print(sysconfig.get_paths()['purelib'])")
sed -i -E 's/("r")(\))( as)/\1, encoding="utf-8") as/g' "$SITE/sapien/wrapper/urdf_loader.py"
sed -i -E 's/(if np.linalg.norm\(delta_twist\) < 1e-4 )(or collide )(or not within_joint_limit:)/\1\3/g' \
  "$SITE/mplib/planner.py"
[ -d envs/curobo/.git ] || git clone -q --branch v0.7.8 --depth 1 https://github.com/NVlabs/curobo.git envs/curobo
(cd envs/curobo && $PIP install -q -e . --no-build-isolation)
$PIP install -q warp-lang==1.12.0 setuptools==69.5.1
# assets (script/_download_assets.sh); with ROBOTWIN_ASSETS the textures and objects are linked and the embodiments
# copied, since update_embodiment_config_path.py writes this checkout's path into them
if [ ! -e assets/objects ]; then
  if [ -n "${ROBOTWIN_ASSETS:-}" ]; then
    ln -s "$ROBOTWIN_ASSETS/background_texture" "$ROBOTWIN_ASSETS/objects" assets/
    cp -r "$ROBOTWIN_ASSETS/embodiments" assets/
  else
    (cd assets && $P/bin/python _download.py && for z in background_texture embodiments objects; do
       unzip -q -o $z.zip && rm -f $z.zip; done)
  fi
  $P/bin/python script/update_embodiment_config_path.py
fi
$PIP install -q -e "$REPO[test]"
install_skills
$PIP install -q numpy==1.26.4 scipy==1.10.1 huggingface_hub==0.25.0   # RoboTwin's pins
cd "$REPO"
done_msg robotwin robotwin/click_bell
