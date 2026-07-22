#!/usr/bin/env bash
# Smoke-test GMR install and (optionally) one LAFAN1 BVH → CSV.
set -euo pipefail

SRC_ROOT="${SRC_ROOT:-/root/work/src}"
GMR_ROOT="${GMR_ROOT:-${SRC_ROOT}/GMR}"
LAFAN1_DIR="${LAFAN1_DIR:-/root/work/data/lafan1}"
ROBOT="${RETARGET_ROBOT:-unitree_g1}"
RUN_ONE="${RUN_ONE:-0}"

echo "[verify_gmr] python: $(python --version 2>&1)"
echo "[verify_gmr] torch:  $(python -c 'import torch; print(torch.__version__, "cuda=", torch.cuda.is_available())')"
echo "[verify_gmr] mujoco: $(python -c 'import mujoco; print(mujoco.__version__)')"

python - <<'PY'
import general_motion_retargeting as gmr
from general_motion_retargeting import GeneralMotionRetargeting
print("[verify_gmr] import general_motion_retargeting OK")
print("[verify_gmr] package:", gmr.__file__)
PY

if [[ ! -d "${LAFAN1_DIR}" ]]; then
  echo "[verify_gmr] WARN: LAFAN1_DIR missing: ${LAFAN1_DIR}（略過實際 retarget）"
  exit 0
fi

sample="$(find "${LAFAN1_DIR}" -maxdepth 1 -name '*.bvh' | sort | head -n 1 || true)"
if [[ -z "${sample}" ]]; then
  echo "[verify_gmr] WARN: no .bvh under ${LAFAN1_DIR}"
  exit 0
fi

echo "[verify_gmr] sample BVH: ${sample}"

if [[ "${RUN_ONE}" == "1" ]]; then
  /root/work/src/docker/retarget_lafan1.sh \
    --robot "${ROBOT}" \
    --bvh_file "${sample}"
  echo "[verify_gmr] single-file retarget OK"
else
  echo "[verify_gmr] 跳過實際 retarget（設 RUN_ONE=1 可跑單檔煙測）"
fi

echo "[verify_gmr] done"
