#!/usr/bin/env bash
# Run the workflow with the available environment.
#
# Examples:
#   bash run.sh config.local.yaml
#   bash run.sh --setup-envs
#   bash run.sh --clean-envs
#   CORES=16 bash run.sh tests/config.tonkinomys_small.yaml
#   SIF=/path/to/genome-assembly-tools.sif bash run.sh config.local.yaml

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Keep environments on a Linux filesystem that supports Perl package filenames.
export SNAKEMAKE_CONDA_PREFIX="${SNAKEMAKE_CONDA_PREFIX:-${XDG_CACHE_HOME:-$HOME/.cache}/snakemake/genome-assembly}"

lock_workflow() {
    exec {workflow_lock}<"$REPO_DIR"
    flock "$@" "$workflow_lock"
}

if [ "${1:-}" = "--clean-envs" ]; then
    if [ "$#" -ne 1 ]; then
        echo "Usage: bash run.sh --clean-envs" >&2
        exit 2
    fi
    if ! lock_workflow -xn; then
        echo "Wait for active workflow runs or environment setup to finish before cleaning." >&2
        exit 1
    fi
    removed=0
    for spec in "$SNAKEMAKE_CONDA_PREFIX"/*.yaml; do
        [[ -f "$spec" && ! -L "$spec" && "${spec##*/}" =~ ^[0-9a-f]{32}_?\.yaml$ ]] || continue
        prefix="${spec%.yaml}"
        if [[ -e "$prefix.env_setup_done" || -L "$prefix.env_setup_done" || -L "$prefix" ]]; then
            continue
        fi
        if [[ -d "$prefix" ]]; then
            rm -rf -- "$prefix"
        elif [[ -e "$prefix" ]]; then
            continue
        fi
        rm -- "$spec"
        printf 'Removed incomplete environment files for %s\n' "${prefix##*/}"
        removed=$((removed + 1))
    done
    if [ "$removed" -eq 0 ]; then
        printf 'No incomplete environment files in %s\n' "$SNAKEMAKE_CONDA_PREFIX"
    fi
    exit 0
fi

SETUP_ENVS=false
if [ "${1:-}" = "--setup-envs" ]; then
    SETUP_ENVS=true
    shift
fi
CORES="${CORES:-16}"
SIF="${SIF:-$REPO_DIR/genome-assembly-tools.sif}"
ENV_NAME="${ENV_NAME:-snakemake-core}"
MAMBA="$(type -P "${MAMBA:-mamba}" || true)"
CONDA="$(type -P "${CONDA:-conda}" || true)"

if [ -z "$MAMBA" ] && [ -x "/home/btv/miniforge3/bin/mamba" ]; then
    MAMBA="/home/btv/miniforge3/bin/mamba"
fi
if [ -z "$CONDA" ] && [ -x "/home/btv/miniforge3/bin/conda" ]; then
    CONDA="/home/btv/miniforge3/bin/conda"
fi

if "$SETUP_ENVS" && [[ $# -eq 0 || "$1" == -* ]]; then
    cd "$REPO_DIR"
    WORKFLOW_ARGS=(--snakefile envs/setup.smk)
else
    CONFIG="${1:-config.yaml}"
    if [ ! -f "$REPO_DIR/$CONFIG" ] && [ ! -f "$CONFIG" ]; then
        echo "Configuration file not found: $CONFIG" >&2
        if "$SETUP_ENVS"; then
            echo "Install all environments with: bash run.sh --setup-envs" >&2
        fi
        exit 1
    fi
    WORKFLOW_ARGS=(--configfile "$CONFIG")
    if [ "$#" -gt 0 ]; then
        shift
    fi
fi

COMMON_ARGS=(
    "${WORKFLOW_ARGS[@]}"
    --cores "$CORES"
    --jobs 1
    --printshellcmds
)

if ! "$SETUP_ENVS" && command -v apptainer >/dev/null 2>&1 && [ -f "$SIF" ]; then
    echo "Running with Apptainer image: $SIF"
    exec apptainer exec \
        --bind "$REPO_DIR:$REPO_DIR" \
        --pwd "$REPO_DIR" \
        "$SIF" \
        snakemake "${COMMON_ARGS[@]}" "$@"
elif ! "$SETUP_ENVS" && command -v singularity >/dev/null 2>&1 && [ -f "$SIF" ]; then
    echo "Running with Singularity image: $SIF"
    exec singularity exec \
        --bind "$REPO_DIR:$REPO_DIR" \
        --pwd "$REPO_DIR" \
        "$SIF" \
        snakemake "${COMMON_ARGS[@]}" "$@"
fi

if [ -z "$MAMBA" ] || [ -z "$CONDA" ]; then
    echo "Local execution requires Mamba to install packages and Conda for Snakemake activation. Install Miniforge or provide a workflow SIF." >&2
    exit 1
fi

export SNAKEMAKE_MAMBA_EXE="$MAMBA"
export SNAKEMAKE_CONDA_EXE="$CONDA"
COMMON_ARGS+=(--sdm conda)

if "$SETUP_ENVS"; then
    lock_workflow -x
    if ! "$MAMBA" run -n "$ENV_NAME" snakemake --version >/dev/null 2>&1; then
        if "$MAMBA" run -n "$ENV_NAME" true >/dev/null 2>&1; then
            "$MAMBA" env update --yes --name "$ENV_NAME" --file "$REPO_DIR/environment.yaml"
        else
            "$MAMBA" env create --yes --name "$ENV_NAME" --file "$REPO_DIR/environment.yaml"
        fi
    fi
    COMMON_ARGS+=(--conda-create-envs-only)
else
    lock_workflow -s
fi

echo "Running $ENV_NAME with Mamba"
echo "Snakemake environment cache: $SNAKEMAKE_CONDA_PREFIX"
exec "$MAMBA" run -n "$ENV_NAME" bash -c '
    export PATH="$1:$PATH"
    shift
    exec "$@"
' bash "$REPO_DIR/scripts/mamba" snakemake "${COMMON_ARGS[@]}" "$@"
