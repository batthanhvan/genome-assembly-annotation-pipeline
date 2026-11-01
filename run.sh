#!/usr/bin/env bash
# Run the workflow with the available environment.
#
# Examples:
#   bash run.sh config.local.yaml
#   CORES=16 bash run.sh tests/config.tonkinomys_small.yaml
#   SIF=/path/to/genome-assembly-tools.sif bash run.sh config.local.yaml

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${1:-config.yaml}"
CORES="${CORES:-16}"
SIF="${SIF:-$REPO_DIR/genome-assembly-tools.sif}"
ENV_NAME="${ENV_NAME:-genome-assembly}"
MAMBA="${MAMBA:-}"
CONDA="${CONDA:-}"

if [ -z "$MAMBA" ]; then
    MAMBA="$(command -v mamba || true)"
fi
if [ -z "$MAMBA" ] && [ -x "/home/btv/miniforge3/bin/mamba" ]; then
    MAMBA="/home/btv/miniforge3/bin/mamba"
fi
if [ -z "$CONDA" ]; then
    CONDA="$(command -v conda || true)"
fi
if [ -z "$CONDA" ] && [ -x "/home/btv/miniforge3/bin/conda" ]; then
    CONDA="/home/btv/miniforge3/bin/conda"
fi

if [ ! -f "$REPO_DIR/$CONFIG" ] && [ ! -f "$CONFIG" ]; then
    echo "Configuration file not found: $CONFIG" >&2
    exit 1
fi

COMMON_ARGS=(
    --configfile "$CONFIG"
    --cores "$CORES"
    --jobs 1
    --printshellcmds
)

if command -v apptainer >/dev/null 2>&1 && [ -f "$SIF" ]; then
    echo "Running with Apptainer image: $SIF"
    exec apptainer exec \
        --bind "$REPO_DIR:$REPO_DIR" \
        --pwd "$REPO_DIR" \
        "$SIF" \
        snakemake "${COMMON_ARGS[@]}" "${@:2}"
fi

if command -v singularity >/dev/null 2>&1 && [ -f "$SIF" ]; then
    echo "Running with Singularity image: $SIF"
    exec singularity exec \
        --bind "$REPO_DIR:$REPO_DIR" \
        --pwd "$REPO_DIR" \
        "$SIF" \
        snakemake "${COMMON_ARGS[@]}" "${@:2}"
fi

if [ -n "$MAMBA" ]; then
    echo "Running Conda environment: $ENV_NAME"
    exec "$MAMBA" run -n "$ENV_NAME" \
        snakemake "${COMMON_ARGS[@]}" "${@:2}"
fi

if [ -n "$CONDA" ]; then
    echo "Running Conda environment: $ENV_NAME"
    exec "$CONDA" run -n "$ENV_NAME" \
        snakemake "${COMMON_ARGS[@]}" "${@:2}"
fi

cat >&2 <<EOF
No supported runtime found.
Provide Apptainer/Singularity with SIF=$SIF, or create the Conda
environment with:

  mamba env create -n $ENV_NAME -f environment.yaml
EOF
exit 1
