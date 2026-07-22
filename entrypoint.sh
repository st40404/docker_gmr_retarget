#!/usr/bin/env bash
set -euo pipefail

run_gmr_setup() {
  if [[ "${SKIP_GMR_SETUP:-}" == "1" ]]; then
    return 0
  fi
  local setup_script="/root/work/src/docker/setup_gmr.sh"
  if [[ -x "${setup_script}" ]]; then
    "${setup_script}" --quiet || echo "[entrypoint] GMR setup failed (non-fatal); run ${setup_script} manually"
  fi
}

case "${1:-terminator}" in
  terminator)
    run_gmr_setup
    if [[ -z "${DISPLAY:-}" ]]; then
      echo "[entrypoint] DISPLAY 未設定，改為 bash"
      shift || true
      exec bash -l "$@"
    fi
    shift || true
    exec terminator -l gmr_retarget "$@"
    ;;
  bash|shell)
    run_gmr_setup
    shift || true
    exec bash -l "$@"
    ;;
  retarget)
    run_gmr_setup
    shift || true
    exec /root/work/src/docker/retarget_lafan1.sh "$@"
    ;;
  verify)
    run_gmr_setup
    shift || true
    exec /root/work/src/docker/verify_gmr.sh "$@"
    ;;
  *)
    run_gmr_setup
    exec "$@"
    ;;
esac
