#!/usr/bin/env bash
# Idempotent GMR install for the retarget container.
# Source lives on the host mount: /root/work/src/GMR
set -euo pipefail

SRC_ROOT="${SRC_ROOT:-/root/work/src}"
GMR_ROOT="${GMR_ROOT:-${SRC_ROOT}/GMR}"

QUIET=0
FORCE_PIP=0

usage() {
  cat <<'EOF'
Usage: setup_gmr.sh [options]

Install GMR (editable) into the container Python so BVH→robot scripts work.

Options:
  --quiet       Print only warnings/errors
  --force-pip   Re-run pip install -e even if already linked
  -h, --help    Show this help

Environment:
  SKIP_GMR_SETUP=1   Skip when invoked from entrypoint.sh
EOF
}

log() {
  if [[ "${QUIET}" -eq 0 ]]; then
    echo "[setup_gmr] $*"
  fi
}

warn() {
  echo "[setup_gmr] WARN: $*" >&2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --quiet) QUIET=1; shift ;;
    --force-pip) FORCE_PIP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) warn "Unknown option: $1"; usage; exit 2 ;;
  esac
done

if [[ ! -f "${GMR_ROOT}/setup.py" ]]; then
  warn "GMR not found at ${GMR_ROOT}; clone https://github.com/YanjieZe/GMR.git to ${SRC_ROOT}/GMR"
  exit 1
fi

pip_install_needed() {
  if [[ "${FORCE_PIP}" -eq 1 ]]; then
    return 0
  fi
  if ! python -c "import general_motion_retargeting" >/dev/null 2>&1; then
    return 0
  fi
  # Prefer editable install pointing at the mounted source
  local loc
  loc="$(python -c "import general_motion_retargeting, os; print(os.path.dirname(os.path.dirname(general_motion_retargeting.__file__)))" 2>/dev/null || true)"
  if [[ "${loc}" != "${GMR_ROOT}" ]]; then
    return 0
  fi
  return 1
}

if pip_install_needed; then
  log "pip install -e ${GMR_ROOT} (--no-deps; runtime deps are baked into the image)"
  # Avoid re-resolving setup.py deps (e.g. opencv-python / numpy>=2) which can
  # conflict with the pinned stack in the Dockerfile.
  pip install -e "${GMR_ROOT}" --no-deps
else
  log "GMR already importable from ${GMR_ROOT}"
fi

log "done"
