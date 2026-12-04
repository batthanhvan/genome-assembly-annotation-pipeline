#!/usr/bin/env bash
# Remove old workflow environments and install them again.
#
# By default this removes:
#   - per-rule Conda environments whose spec no longer matches envs/*.yaml
#     (left behind after an env file changes), and
#   - the snakemake-core environment built from environment.yaml,
# then reinstalls everything with `run.sh --setup-envs`.
#
# Usage:
#   bash reinstall_envs.sh              # stale rule envs + snakemake-core
#   bash reinstall_envs.sh --all        # every rule env + snakemake-core
#   bash reinstall_envs.sh --keep-core  # leave snakemake-core untouched
#   bash reinstall_envs.sh --dry-run    # only list what would be removed
#   bash reinstall_envs.sh --yes        # do not ask for confirmation

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Same defaults as run.sh.
export SNAKEMAKE_CONDA_PREFIX="${SNAKEMAKE_CONDA_PREFIX:-${XDG_CACHE_HOME:-$HOME/.cache}/snakemake/genome-assembly}"
ENV_NAME="${ENV_NAME:-snakemake-core}"
MAMBA="$(type -P "${MAMBA:-mamba}" || true)"
if [ -z "$MAMBA" ] && [ -x "$HOME/miniforge3/bin/mamba" ]; then
    MAMBA="$HOME/miniforge3/bin/mamba"
fi

ALL=false
KEEP_CORE=false
DRY_RUN=false
ASSUME_YES=false
for arg in "$@"; do
    case "$arg" in
        --all) ALL=true ;;
        --keep-core) KEEP_CORE=true ;;
        --dry-run) DRY_RUN=true ;;
        --yes|-y) ASSUME_YES=true ;;
        -h|--help) sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $arg (see --help)" >&2; exit 2 ;;
    esac
done

if [ -z "$MAMBA" ]; then
    echo "Mamba not found. Install Miniforge or set MAMBA=/path/to/mamba." >&2
    exit 1
fi

# Snakemake stores a copy of each env file as <hash>[_].yaml next to the env
# directory; an env is current when that copy matches one of envs/*.yaml.
is_current_spec() {
    local spec="$1" current
    for current in "$REPO_DIR"/envs/*.yaml; do
        cmp -s "$spec" "$current" && return 0
    done
    return 1
}

targets=()
if [ -d "$SNAKEMAKE_CONDA_PREFIX" ]; then
    for spec in "$SNAKEMAKE_CONDA_PREFIX"/*.yaml; do
        [[ -f "$spec" && ! -L "$spec" && "${spec##*/}" =~ ^[0-9a-f]{32}_?\.yaml$ ]] || continue
        if ! "$ALL" && is_current_spec "$spec"; then
            continue
        fi
        targets+=("${spec%.yaml}")
    done
fi

core_exists=false
if ! "$KEEP_CORE" && "$MAMBA" env list 2>/dev/null | awk '{print $1}' | grep -qx "$ENV_NAME"; then
    core_exists=true
fi

echo "Environment cache: $SNAKEMAKE_CONDA_PREFIX"
if [ "${#targets[@]}" -eq 0 ]; then
    echo "Rule environments to remove: none"
else
    echo "Rule environments to remove:"
    for prefix in "${targets[@]}"; do
        name="$(sed -n 's/^name: *//p' "$prefix.yaml" | head -1)"
        printf '  %s  (%s)\n' "${prefix##*/}" "${name:-unnamed}"
    done
fi
if "$KEEP_CORE"; then
    echo "Core environment: kept ($ENV_NAME)"
elif "$core_exists"; then
    echo "Core environment to remove and recreate: $ENV_NAME"
else
    echo "Core environment: $ENV_NAME not installed, will be created"
fi

if "$DRY_RUN"; then
    echo "Dry run: nothing removed."
    exit 0
fi

if ! "$ASSUME_YES"; then
    read -r -p "Remove these environments and reinstall? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || { echo "Cancelled."; exit 1; }
fi

# Take the same lock as run.sh so no workflow run uses the envs being removed.
exec {workflow_lock}<"$REPO_DIR"
if ! flock -xn "$workflow_lock"; then
    echo "A workflow run or environment setup is active; wait for it to finish." >&2
    exit 1
fi

for prefix in "${targets[@]}"; do
    rm -rf -- "$prefix"
    rm -f -- "$prefix.yaml" "$prefix.env_setup_done" "$prefix.env_setup_start"
    printf 'Removed %s\n' "${prefix##*/}"
done

if "$core_exists"; then
    "$MAMBA" env remove --yes --name "$ENV_NAME"
fi

# Release the lock; run.sh --setup-envs takes it again.
exec {workflow_lock}<&-

exec bash "$REPO_DIR/run.sh" --setup-envs
