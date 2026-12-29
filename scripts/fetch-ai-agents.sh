#!/usr/bin/env bash
# Download and stage standalone Linux x86_64 binaries for agy and grok.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE_BINS="${REPO_ROOT}/build/staged-bins"
STAGE_COMP="${REPO_ROOT}/build/staged-completions"

DO_AGY=1
DO_GROK=1
FORCE=0

usage() {
    cat <<'EOF'
Usage: fetch-ai-agents.sh [options]

Download standalone glibc ELF binaries for Antigravity CLI (agy) and Grok Build
(grok) into build/staged-bins/, plus shell completions in build/staged-completions/.

Options:
  --agy-only    Only fetch agy
  --grok-only   Only fetch grok
  --force       Re-download even if cached in build/staged-bins/
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --agy-only)  DO_AGY=1; DO_GROK=0; shift ;;
        --grok-only) DO_AGY=0; DO_GROK=1; shift ;;
        --force)     FORCE=1; shift ;;
        -h|--help)   usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

mkdir -p "$STAGE_BINS" "${STAGE_COMP}/bash" "${STAGE_COMP}/zsh" "${STAGE_COMP}/fish"

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

verify_elf_and_run() {
    local bin="$1"
    local name="$2"
    if [[ ! -s "$bin" ]]; then
        echo "Error: ${name} binary is missing or empty: ${bin}" >&2
        exit 1
    fi
    if command -v file >/dev/null 2>&1; then
        local desc
        desc="$(file -b "$bin")"
        if [[ "$desc" != *ELF* ]]; then
            echo "Error: ${name} is not an ELF binary (${desc})" >&2
            exit 1
        fi
    fi
    if ! "$bin" --version </dev/null >/dev/null 2>&1; then
        echo "Error: ${name} failed --version check" >&2
        exit 1
    fi
}

fetch_agy() {
    local out="${STAGE_BINS}/agy"
    if [[ $FORCE -eq 0 && -x "$out" ]]; then
        echo "[agy] Using cached binary: $out"
        return 0
    fi
    echo "[agy] Downloading Antigravity CLI..."
    mkdir -p "${TMPDIR}/agy-bin"
    curl -fsSL https://antigravity.google/cli/install.sh | bash -s -- --dir "${TMPDIR}/agy-bin"
    local real_bin
    real_bin="$(readlink -f "${TMPDIR}/agy-bin/agy")"
    verify_elf_and_run "$real_bin" "agy"
    install -Dm755 "$real_bin" "$out"
    echo "[agy] Staged: $out ($("$out" --version 2>&1 | head -n1))"
}

fetch_grok() {
    local out="${STAGE_BINS}/grok"
    if [[ $FORCE -eq 0 && -x "$out" ]]; then
        echo "[grok] Using cached binary: $out"
        return 0
    fi
    echo "[grok] Downloading Grok Build CLI..."
    mkdir -p "${TMPDIR}/grok-home" "${TMPDIR}/grok-bin"
    HOME="${TMPDIR}/grok-home" GROK_BIN_DIR="${TMPDIR}/grok-bin" \
        bash -c 'curl -fsSL https://x.ai/cli/install.sh | bash'
    local real_bin
    # Critical: x.ai installer symlinks $GROK_BIN_DIR/grok -> $HOME/.grok/downloads/grok-linux-x86_64.
    # Always dereference with readlink -f so we stage the actual ELF binary, never a dangling symlink.
    real_bin="$(readlink -f "${TMPDIR}/grok-bin/grok")"
    verify_elf_and_run "$real_bin" "grok"
    install -Dm755 "$real_bin" "$out"

    # Best-effort shell completions
    "$out" completions bash > "${STAGE_COMP}/bash/grok" 2>/dev/null || rm -f "${STAGE_COMP}/bash/grok"
    "$out" completions zsh  > "${STAGE_COMP}/zsh/_grok" 2>/dev/null || rm -f "${STAGE_COMP}/zsh/_grok"
    "$out" completions fish > "${STAGE_COMP}/fish/grok.fish" 2>/dev/null || rm -f "${STAGE_COMP}/fish/grok.fish"

    echo "[grok] Staged: $out ($("$out" --version 2>&1 | head -n1))"
}

[[ $DO_AGY -eq 1 ]] && fetch_agy
[[ $DO_GROK -eq 1 ]] && fetch_grok
echo "Staged agent binaries in: ${STAGE_BINS}"
