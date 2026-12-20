#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# Locate SDK root (supports both LinglongAMG/linglongamg_samples/ and sibling ../LinglongAMG/)
if [[ -n "${AMG_ROOT:-}" ]]; then
  :
elif [[ -f "$SCRIPT_DIR/../lib/linglongamg.h" ]]; then
  AMG_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)
elif [[ -f "$SCRIPT_DIR/../LinglongAMG/lib/linglongamg.h" ]]; then
  AMG_ROOT=$(cd -- "$SCRIPT_DIR/../LinglongAMG" && pwd)
else
  echo "Error: cannot locate LinglongAMG SDK (set AMG_ROOT=/path/to/LinglongAMG)." >&2
  exit 1
fi

# Auto-detect PLATFORM if not explicitly specified
if [[ -z "${PLATFORM:-}" ]]; then
  if [[ -n "${CUDA_HOME:-}" || -d "/usr/local/cuda" ]] || command -v nvcc >/dev/null 2>&1; then
    PLATFORM="CUDA"
  elif [[ -n "${ROCM_PATH:-}" || -d "/opt/dtk" ]] || command -v hipcc >/dev/null 2>&1; then
    PLATFORM="HIP"
  elif [[ -n "${HPCC_PATH:-}" ]]; then
    PLATFORM="HCR"
  elif [[ -n "${MUSA_HOME:-}" ]]; then
    PLATFORM="MUSA"
  elif command -v icpx >/dev/null 2>&1; then
    PLATFORM="SYCL"
  else
    PLATFORM="CUDA"
  fi
fi

# Ensure SDK and vendor runtime libraries are on LD_LIBRARY_PATH
export LD_LIBRARY_PATH="$AMG_ROOT/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
for extra_lib in \
  "${CUDA_HOME:-}/lib64" \
  "${CUDA_PATH:-}/lib64" \
  "/usr/local/cuda/lib64" \
  "${ROCM_PATH:-}/lib" \
  "/opt/dtk/lib" \
  "${MUSA_HOME:-}/lib"; do
  if [[ -n "$extra_lib" && -d "$extra_lib" ]]; then
    export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$extra_lib"
  fi
done

make_args=("PLATFORM=$PLATFORM" "AMG_ROOT=$AMG_ROOT")
if [[ "$PLATFORM" == "CUDA" && -z "${CUDA_ROOT:-}" ]]; then
  if [[ -n "${CUDA_HOME:-}" ]]; then
    make_args+=("CUDA_ROOT=$CUDA_HOME")
  elif [[ -d "/usr/local/cuda" ]]; then
    make_args+=("CUDA_ROOT=/usr/local/cuda")
  fi
fi

echo "[1/2] Building linglongamg_test_${PLATFORM} (AMG_ROOT=$AMG_ROOT) ..."
make -C "$SCRIPT_DIR" "${make_args[@]}"

EXE="$SCRIPT_DIR/linglongamg_test_${PLATFORM}"
if [[ ! -x "$EXE" ]]; then
  echo "Error: compiled binary not found: $EXE" >&2
  exit 1
fi

echo "[2/2] Running $EXE ..."
cd "$SCRIPT_DIR"
if [[ $# -eq 0 ]]; then
  exec "$EXE" -A "$SCRIPT_DIR/spe10.cbd" -c "$SCRIPT_DIR/linglongamg_config.json"
else
  exec "$EXE" "$@"
fi
