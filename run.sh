#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_SRC="$(cd "${SCRIPT_DIR}/.." && pwd)"

IMAGE_NAME="${IMAGE_NAME:-gmr-retarget}"
CONTAINER_NAME="${CONTAINER_NAME:-gmr-retarget}"

# LAFAN1 BVH on host (override if your path differs)
LAFAN1_HOST_DIR="${LAFAN1_HOST_DIR:-${LOCAL_SRC}/ubisoft-laforge-animation-dataset-master/lafan1/lafan1}"

# Default robot for retarget scripts inside the container
RETARGET_ROBOT="${RETARGET_ROBOT:-unitree_g1}"

mkdir -p "${LOCAL_SRC}/motions/g1" "${LOCAL_SRC}/motions/pkl"

allow_x11() {
  if command -v xhost >/dev/null 2>&1; then
    xhost +local:docker >/dev/null 2>&1 || xhost +local:root >/dev/null 2>&1 || true
  fi
}

docker_run() {
  local entry_cmd=("$@")
  local -a mounts=(
    -v "${LOCAL_SRC}:/root/work/src"
  )

  if [[ -d "${LAFAN1_HOST_DIR}" ]]; then
    mounts+=(-v "${LAFAN1_HOST_DIR}:/root/work/data/lafan1:ro")
  else
    echo "[run.sh] WARN: LAFAN1_HOST_DIR 不存在: ${LAFAN1_HOST_DIR}" >&2
    echo "[run.sh]       請設定 LAFAN1_HOST_DIR=/path/to/lafan1/*.bvh 後再執行" >&2
  fi

  docker run --rm -it \
    --name "${CONTAINER_NAME}" \
    --gpus all \
    --network host \
    --init \
    --shm-size=4g \
    -e DISPLAY="${DISPLAY:-:0}" \
    -e RETARGET_ROBOT="${RETARGET_ROBOT}" \
    -e LAFAN1_DIR=/root/work/data/lafan1 \
    -e MOTIONS_DIR=/root/work/src/motions \
    -e MUJOCO_GL="${MUJOCO_GL:-egl}" \
    -v /tmp/.X11-unix:/tmp/.X11-unix:rw \
    "${mounts[@]}" \
    "${IMAGE_NAME}" \
    "${entry_cmd[@]}"
}

allow_x11

case "${1:-}" in
  bash|shell)
    echo "[run.sh] 進入互動 Shell（不開 Terminator）"
    shift || true
    docker_run bash "$@"
    ;;
  retarget)
    # ./run.sh retarget [extra args for retarget_lafan1.sh]
    shift || true
    echo "[run.sh] 直接執行批次 retarget（headless）"
    docker_run retarget "$@"
    ;;
  -h|--help)
    cat <<EOF
用法:
  ./run.sh                 開啟 Terminator（雙面板 Shell）
  ./run.sh bash            不開 Terminator，直接進 bash
  ./run.sh retarget [...]  直接跑 docker/retarget_lafan1.sh（可帶參數）

環境變數:
  IMAGE_NAME          預設 gmr-retarget
  CONTAINER_NAME      預設 gmr-retarget
  LAFAN1_HOST_DIR     主機 LAFAN1 BVH 目錄
                      預設: ${LAFAN1_HOST_DIR}
  RETARGET_ROBOT      目標機器人（預設 unitree_g1；之後可改成自己的機器人）
  MUJOCO_GL           預設 egl（無頭）；可視化可設 glfw 並確保 X11

首次請先:
  ./build.sh

主機若要 MuJoCo 視窗:
  xhost +local:docker
EOF
    ;;
  *)
    echo "[run.sh] 啟動 Terminator"
    docker_run terminator
    ;;
esac
