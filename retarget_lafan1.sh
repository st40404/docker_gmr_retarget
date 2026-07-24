#!/usr/bin/env bash
# LAFAN1 BVH → GMR PKL → BeyondMimic-compatible CSV
set -euo pipefail

SRC_ROOT="${SRC_ROOT:-/root/work/src}"
GMR_ROOT="${GMR_ROOT:-${SRC_ROOT}/GMR}"
LAFAN1_DIR="${LAFAN1_DIR:-/root/work/data/lafan1}"
MOTIONS_DIR="${MOTIONS_DIR:-${SRC_ROOT}/motions}"
ROBOT="${RETARGET_ROBOT:-unitree_g1}"
TARGET_FPS="${TARGET_FPS:-30}"
OVERRIDE=0
SINGLE_FILE=""
SRC_FOLDER=""
TGT_FOLDER=""

usage() {
  cat <<EOF
Usage: retarget_lafan1.sh [options]

Retarget LAFAN1 BVH motions to robot CSV (default robot: unitree_g1).

Options:
  --robot NAME          Target robot (default: \${RETARGET_ROBOT:-unitree_g1})
  --src_folder DIR      BVH folder (default: \${LAFAN1_DIR})
  --tgt_folder DIR      PKL output folder (default: motions/pkl/<robot>)
  --bvh_file PATH       Retarget a single BVH instead of the whole folder
  --target_fps N        FPS stored in PKL (default: 30)
  --override            Overwrite existing PKL files
  -h, --help            Show this help

Examples:
  # 整包 LAFAN1 → G1 CSV
  retarget_lafan1.sh

  # 單檔 G1
  retarget_lafan1.sh --bvh_file /root/work/data/lafan1/walk1_subject1.bvh --override

  # 單檔 Ti5 T170
  retarget_lafan1.sh --robot ti5_t170 \
    --bvh_file /root/work/data/lafan1/walk3_subject4.bvh --override

  # 之後換成自己的機器人（需先在 GMR 註冊 robot name）
  RETARGET_ROBOT=my_robot retarget_lafan1.sh
EOF
}

pkl_to_csv_one() {
  local pkl_path="$1"
  local csv_out="$2"
  python - <<PY
import pickle, os
import numpy as np

pkl_path = ${pkl_path@Q}
csv_out = ${csv_out@Q}
with open(pkl_path, "rb") as f:
    motion_data = pickle.load(f)
dof_pos = motion_data["dof_pos"]
frame_rate = motion_data["fps"]
motion = np.zeros((dof_pos.shape[0], dof_pos.shape[1] + 7), dtype=np.float32)
motion[:, :3] = motion_data["root_pos"]
motion[:, 3:7] = motion_data["root_rot"]
motion[:, 7:] = dof_pos
if frame_rate > 30:
    downsample_factor = frame_rate / 30.0
    indices = np.arange(0, motion.shape[0], downsample_factor).astype(int)
    motion = motion[indices]
os.makedirs(os.path.dirname(csv_out) or ".", exist_ok=True)
np.savetxt(csv_out, motion, delimiter=",")
print(f"Saved to {csv_out}  shape={motion.shape}")
PY
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --robot) ROBOT="$2"; shift 2 ;;
    --src_folder) SRC_FOLDER="$2"; shift 2 ;;
    --tgt_folder) TGT_FOLDER="$2"; shift 2 ;;
    --bvh_file) SINGLE_FILE="$2"; shift 2 ;;
    --target_fps) TARGET_FPS="$2"; shift 2 ;;
    --override) OVERRIDE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

SRC_FOLDER="${SRC_FOLDER:-${LAFAN1_DIR}}"
TGT_FOLDER="${TGT_FOLDER:-${MOTIONS_DIR}/pkl/${ROBOT}}"
# BeyondMimic 慣用 motions/g1/；其他機器人用 robot 名稱當資料夾
if [[ -n "${CSV_DIR_OVERRIDE:-}" ]]; then
  CSV_DIR="${CSV_DIR_OVERRIDE}"
elif [[ "${ROBOT}" == "unitree_g1" ]]; then
  CSV_DIR="${MOTIONS_DIR}/g1"
else
  CSV_DIR="${MOTIONS_DIR}/${ROBOT}"
fi

if [[ ! -d "${GMR_ROOT}" ]]; then
  echo "[retarget] ERROR: GMR not found at ${GMR_ROOT}" >&2
  exit 1
fi

if [[ -n "${SINGLE_FILE}" ]]; then
  if [[ ! -f "${SINGLE_FILE}" ]]; then
    echo "[retarget] ERROR: BVH not found: ${SINGLE_FILE}" >&2
    exit 1
  fi
else
  if [[ ! -d "${SRC_FOLDER}" ]]; then
    echo "[retarget] ERROR: BVH folder not found: ${SRC_FOLDER}" >&2
    echo "[retarget] 請確認 run.sh 有掛載 LAFAN1_HOST_DIR，或傳 --src_folder" >&2
    exit 1
  fi
fi

mkdir -p "${TGT_FOLDER}" "${CSV_DIR}"
cd "${GMR_ROOT}"

if [[ -n "${SINGLE_FILE}" ]]; then
  base="$(basename "${SINGLE_FILE}" .bvh)"
  pkl_path="${TGT_FOLDER}/${base}.pkl"
  echo "[retarget] single: ${SINGLE_FILE} → ${pkl_path} (robot=${ROBOT})"

  if [[ -f "${pkl_path}" && "${OVERRIDE}" -eq 0 ]]; then
    echo "[retarget] PKL 已存在，跳過 retarget（若要重算請加 --override）: ${pkl_path}"
  else
    tmp_src="$(mktemp -d /tmp/gmr_bvh_XXXXXX)"
    ln -s "$(realpath "${SINGLE_FILE}")" "${tmp_src}/${base}.bvh"
    EXTRA=()
    if [[ "${OVERRIDE}" -eq 1 ]]; then
      EXTRA+=(--override)
    fi
    python scripts/bvh_to_robot_dataset.py \
      --src_folder "${tmp_src}" \
      --tgt_folder "${TGT_FOLDER}" \
      --robot "${ROBOT}" \
      --target_fps "${TARGET_FPS}" \
      "${EXTRA[@]}"
    rm -rf "${tmp_src}"
  fi

  if [[ ! -f "${pkl_path}" ]]; then
    echo "[retarget] ERROR: expected PKL missing: ${pkl_path}" >&2
    exit 1
  fi

  echo "[retarget] converting PKL → CSV (only this file → ${CSV_DIR}/${base}.csv)"
  pkl_to_csv_one "${pkl_path}" "${CSV_DIR}/${base}.csv"
  echo "[retarget] 本次只更新: ${base}.pkl / ${base}.csv"
  echo "[retarget] 同目錄其他檔案是先前跑的結果，不會被這次 --bvh_file 覆寫"
else
  echo "[retarget] batch: ${SRC_FOLDER} → ${TGT_FOLDER} (robot=${ROBOT})"
  EXTRA=()
  if [[ "${OVERRIDE}" -eq 1 ]]; then
    EXTRA+=(--override)
  fi
  python scripts/bvh_to_robot_dataset.py \
    --src_folder "${SRC_FOLDER}" \
    --tgt_folder "${TGT_FOLDER}" \
    --robot "${ROBOT}" \
    --target_fps "${TARGET_FPS}" \
    "${EXTRA[@]}"

  echo "[retarget] converting all PKL → CSV under ${CSV_DIR}"
  # Write directly to motions/<robot>/；不保留 pkl/.../csv 重複副本
  find "${TGT_FOLDER}" -maxdepth 1 -type f -name '*.pkl' -print0 \
    | while IFS= read -r -d '' pkl; do
        base="$(basename "${pkl}" .pkl)"
        pkl_to_csv_one "${pkl}" "${CSV_DIR}/${base}.csv"
      done
fi

# 清掉舊版腳本留下的中間 csv 目錄（若存在）
if [[ -d "${TGT_FOLDER}/csv" ]]; then
  echo "[retarget] removing duplicate intermediate dir: ${TGT_FOLDER}/csv"
  rm -rf "${TGT_FOLDER}/csv"
fi

echo "[retarget] done"
echo "  PKL: ${TGT_FOLDER}"
echo "  CSV: ${CSV_DIR}"
echo "  下一步（BeyondMimic）: csv_to_npz.py --input_file ${CSV_DIR}/<name>.csv --input_fps 30 --output_fps 50"
