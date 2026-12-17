# Shared helpers for setup/<benchmark>.sh (sourced). Environments go to $ENVS (default <repo>/envs), simulator
# checkouts to $SRC (default <repo>/third_party). Needs uv (https://docs.astral.sh/uv/) and git.
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ENVS=${ENVS:-$REPO/envs}; SRC=${SRC:-$REPO/third_party}
case "${1:-}" in -h|--help) sed -n '2,/^source/{/^source/d;s/^# \{0,1\}//;p}' "$0"; exit 0 ;; esac
mkdir -p "$ENVS" "$SRC"
command -v uv >/dev/null || { echo "install uv first: curl -LsSf https://astral.sh/uv/install.sh | sh"; exit 1; }
mkvenv() {   # mkvenv NAME PYTHON_VERSION -> $ENVS/NAME, activated
  [ -x "$ENVS/$1/bin/python" ] || uv venv -q -p "$2" "$ENVS/$1"
  export VIRTUAL_ENV=$ENVS/$1 PATH=$ENVS/$1/bin:$PATH
}
pin_checkout() {   # pin_checkout URL COMMIT DIR
  [ -d "$3/.git" ] || git clone -q "$1" "$3"
  git -C "$3" fetch -q origin && git -C "$3" checkout -q "$2"
}
install_arise() {   # ARISE (with pytest), the pinned Graph-as-Policy runtime and the open-robot-skills catalog
  uv pip install -q -e "$REPO[test]"
  install_skills
}
install_skills() {   # the open-robot-skills catalog, named in site.toml
  pin_checkout https://github.com/graph-robots/open-robot-skills.git 752dfbd96968d4d08379f8111765efbf6457800b "$SRC/open-robot-skills"
  if [ ! -f "$REPO/site.toml" ]; then
    sed "s|^vision = \[\]|vision = [\"$SRC/open-robot-skills\"]|" "$REPO/site.example.toml" > "$REPO/site.toml"
  fi
}
write_env() {   # write_env NAME PYTHON [EXPORT_LINE...] -> $ENVS/NAME.env (sets PY and the benchmark's variables)
  local name=$1 py=$2; shift 2
  { echo "export PY=$py"; for line in "$@"; do echo "$line"; done; } > "$ENVS/$name.env"
}
done_msg() {   # done_msg NAME TASK
  echo "ready: source $ENVS/$1.env, then"
  echo "  \$PY scripts/write.py --task $2 --out work/${2##*/} --dry-run"
}
