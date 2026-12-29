#!/usr/bin/env bash
# Stage Cachy AI Rescue overlay on top of CachyOS/CachyOS-Live-ISO and build the ISO.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_URL="https://github.com/CachyOS/CachyOS-Live-ISO.git"
UPSTREAM_REF="master"
UPSTREAM_DIR="${REPO_ROOT}/upstream/CachyOS-Live-ISO"
BUILD_DIR="${REPO_ROOT}/build"
PROFILE_DIR="${BUILD_DIR}/profile"
OUT_DIR="${REPO_ROOT}/out"
WORK_DIR="${BUILD_DIR}/work"
STAGE_BINS="${BUILD_DIR}/staged-bins"
STAGE_COMP="${BUILD_DIR}/staged-completions"
MIRRORLIST_URL="https://github.com/CachyOS/CachyOS-PKGBUILDS/raw/master/cachyos-mirrorlist/cachyos-mirrorlist"

STAGE_ONLY=0
SKIP_AGENTS=0
BUILD_IN_RAM=0
CLEAN=0
UPDATE_UPSTREAM=0
COMP="xz"

usage() {
    cat <<'EOF'
Usage: build-iso.sh [options]

Options:
  --stage-only        Assemble build/profile/ without running mkarchiso (no sudo needed)
  --skip-agents       Do not fetch or bundle agy / grok into the ISO
  --fast              Use zstd squashfs compression (5-10x faster builds, slightly larger ISO)
  --comp <xz|zstd>    Choose squashfs compression algorithm (default: xz)
  --in-ram            Use tmpfs work dir if system has >23 GB RAM
  --clean             Remove build/ before staging
  --update-upstream   Fetch/reset upstream CachyOS-Live-ISO cache
  --upstream-ref <r>  Git branch or tag for CachyOS-Live-ISO (default: master)
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --stage-only)      STAGE_ONLY=1; shift ;;
        --skip-agents)     SKIP_AGENTS=1; shift ;;
        --fast)            COMP="zstd"; shift ;;
        --comp)
            COMP="${2:-}"
            if [[ "$COMP" != "xz" && "$COMP" != "zstd" ]]; then
                echo "Error: --comp must be 'xz' or 'zstd' (got '${COMP}')" >&2
                exit 1
            fi
            shift 2
            ;;
        --in-ram)          BUILD_IN_RAM=1; shift ;;
        --clean)           CLEAN=1; shift ;;
        --update-upstream) UPDATE_UPSTREAM=1; shift ;;
        --upstream-ref)    UPSTREAM_REF="${2:-}"; shift 2 ;;
        -h|--help)         usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

strip_pkg_list() {
    local file="$1"
    sed -e 's/#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$file" | grep -v '^$' || true
}

if [[ $CLEAN -eq 1 ]]; then
    echo ">>> Cleaning ${BUILD_DIR}..."
    if [[ -d "$WORK_DIR" ]]; then
        sudo rm -rf "$WORK_DIR"
    fi
    rm -rf "$BUILD_DIR"
fi

# 1. Fetch or update upstream CachyOS-Live-ISO
mkdir -p "${REPO_ROOT}/upstream"
if [[ ! -d "${UPSTREAM_DIR}/.git" ]]; then
    echo ">>> Cloning ${UPSTREAM_URL} (${UPSTREAM_REF})..."
    git clone --depth 1 --branch "$UPSTREAM_REF" "$UPSTREAM_URL" "$UPSTREAM_DIR"
elif [[ $UPDATE_UPSTREAM -eq 1 ]]; then
    echo ">>> Updating upstream cache (${UPSTREAM_REF})..."
    git -C "$UPSTREAM_DIR" fetch --depth 1 origin "$UPSTREAM_REF"
    git -C "$UPSTREAM_DIR" checkout -f FETCH_HEAD
else
    echo ">>> Using cached upstream: ${UPSTREAM_DIR}"
fi

# Validate expected upstream layout
for req in "archiso/packages_desktop.x86_64" "archiso/profiledef.sh" "archiso/airootfs" "archiso/grub/grub.cfg"; do
    if [[ ! -e "${UPSTREAM_DIR}/${req}" ]]; then
        echo "Error: expected upstream path missing: ${UPSTREAM_DIR}/${req}" >&2
        exit 1
    fi
done

# 2. Copy upstream archiso profile into build/profile/
echo ">>> Staging profile into ${PROFILE_DIR}..."
rm -rf "$PROFILE_DIR"
mkdir -p "$BUILD_DIR"
cp -a "${UPSTREAM_DIR}/archiso" "$PROFILE_DIR"

# 3. Merge packages_desktop.x86_64 + packages/extra.x86_64 - packages/remove.x86_64
echo ">>> Merging package lists..."
tmp_pkg="$(mktemp)"
tmp_rm="$(mktemp)"
trap 'rm -f "$tmp_pkg" "$tmp_rm"' EXIT

strip_pkg_list "${PROFILE_DIR}/packages_desktop.x86_64" > "$tmp_pkg"
strip_pkg_list "${REPO_ROOT}/packages/extra.x86_64" >> "$tmp_pkg"
strip_pkg_list "${REPO_ROOT}/packages/remove.x86_64" > "$tmp_rm"

if [[ -s "$tmp_rm" ]]; then
    grep -Fxv -f "$tmp_rm" "$tmp_pkg" | LC_ALL=C sort -u > "${PROFILE_DIR}/packages.x86_64"
else
    LC_ALL=C sort -u "$tmp_pkg" > "${PROFILE_DIR}/packages.x86_64"
fi

# 4. Overlay custom airootfs files
echo ">>> Applying overlay/airootfs/..."
cp -a "${REPO_ROOT}/overlay/airootfs/." "${PROFILE_DIR}/airootfs/"

# 5. Copy canonical workspace into /etc/skel/rescue-workspace/
echo ">>> Installing workspace into /etc/skel/rescue-workspace/..."
rm -rf "${PROFILE_DIR}/airootfs/etc/skel/rescue-workspace"
mkdir -p "${PROFILE_DIR}/airootfs/etc/skel/rescue-workspace"
cp -a "${REPO_ROOT}/overlay/airootfs/usr/local/share/cachy-ai-rescue/workspace/." \
    "${PROFILE_DIR}/airootfs/etc/skel/rescue-workspace/"

# 6. Bundle agy & grok standalone binaries unless skipped
STAGED_AGENTS=()
if [[ $SKIP_AGENTS -eq 0 ]]; then
    if [[ ! -x "${STAGE_BINS}/agy" || ! -x "${STAGE_BINS}/grok" ]]; then
        echo ">>> Fetching AI agent binaries..."
        "${REPO_ROOT}/scripts/fetch-ai-agents.sh"
    fi
    for agent in agy grok; do
        if [[ -x "${STAGE_BINS}/${agent}" ]]; then
            install -Dm755 "${STAGE_BINS}/${agent}" "${PROFILE_DIR}/airootfs/usr/local/bin/${agent}"
            STAGED_AGENTS+=("/usr/local/bin/${agent}")
        fi
    done
    # Install optional shell completions if staged
    if [[ -f "${STAGE_COMP}/bash/grok" ]]; then
        install -Dm644 "${STAGE_COMP}/bash/grok" "${PROFILE_DIR}/airootfs/usr/share/bash-completion/completions/grok"
    fi
    if [[ -f "${STAGE_COMP}/zsh/_grok" ]]; then
        install -Dm644 "${STAGE_COMP}/zsh/_grok" "${PROFILE_DIR}/airootfs/usr/share/zsh/site-functions/_grok"
    fi
    if [[ -f "${STAGE_COMP}/fish/grok.fish" ]]; then
        install -Dm644 "${STAGE_COMP}/fish/grok.fish" "${PROFILE_DIR}/airootfs/usr/share/fish/vendor_completions.d/grok.fish"
    fi
else
    echo ">>> Skipping AI agent bundling (--skip-agents)"
fi

# 7. Upstream profile preparation (mirrors util-iso.sh without touching host /usr/bin/mkarchiso)
ISO_VERSION_TAG="$(date +%y%m%d)"
echo ">>> Fetching fresh CachyOS mirrorlist..."
mkdir -p "${PROFILE_DIR}/airootfs/etc/pacman.d"
curl -fsSL "$MIRRORLIST_URL" -o "${PROFILE_DIR}/airootfs/etc/pacman.d/cachyos-mirrorlist"

echo ">>> Configuring display manager and systemd overrides..."
mkdir -p "${PROFILE_DIR}/airootfs/etc/systemd/system"
rm -f "${PROFILE_DIR}/airootfs/etc/systemd/system/display-manager.service"
ln -sf /usr/lib/systemd/system/plasmalogin.service \
    "${PROFILE_DIR}/airootfs/etc/systemd/system/display-manager.service"
ln -sf /dev/null "${PROFILE_DIR}/airootfs/etc/systemd/system/cachyos-rate-mirrors.timer"

printf 'ZPOOL_VDEV_NAME_PATH=1\n' > "${PROFILE_DIR}/airootfs/etc/environment"
printf '%s\n' "$ISO_VERSION_TAG" > "${PROFILE_DIR}/airootfs/etc/version-tag"
printf 'desktop\n' > "${PROFILE_DIR}/airootfs/etc/edition-tag"

sed -i "s/CACHYOS_VERSION=\".*\"/CACHYOS_VERSION=\"${ISO_VERSION_TAG}\"/" "${PROFILE_DIR}/grub/grub.cfg"

# 8. Patch profiledef.sh cleanly (append file_permissions+= instead of brittle in-place edits)
echo ">>> Patching profiledef.sh..."
EPOCH="${SOURCE_DATE_EPOCH:-$(date +%s)}"
ISO_LABEL="CAIR_$(date --date="@${EPOCH}" +%Y%m)"

sed -i \
    -e 's/^iso_name=.*/iso_name="cachy-ai-rescue"/' \
    -e "s/^iso_label=.*/iso_label=\"${ISO_LABEL}\"/" \
    -e 's/^iso_publisher=.*/iso_publisher="Cachy AI Rescue"/' \
    -e 's/^iso_application=.*/iso_application="Cachy AI Rescue Live\/Diagnostic ISO"/' \
    "${PROFILE_DIR}/profiledef.sh"

{
    cat <<'EOF'

# Cachy AI Rescue permissions
file_permissions+=(
  ["/etc/motd"]="0:0:644"
  ["/usr/local/share/cachy-ai-rescue"]="0:0:755"
  ["/usr/local/bin/rescue-launcher"]="0:0:755"
  ["/usr/local/bin/rescue-triage"]="0:0:755"
  ["/usr/local/bin/rescue-mount"]="0:0:755"
  ["/usr/local/bin/rescue-persist"]="0:0:755"
  ["/usr/local/bin/rescue-update-agents"]="0:0:755"
EOF
    for agent_path in "${STAGED_AGENTS[@]}"; do
        printf '  ["%s"]="0:0:755"\n' "$agent_path"
    done
    printf ')\n'
} >> "${PROFILE_DIR}/profiledef.sh"

if [[ "$COMP" == "zstd" ]]; then
    cat >> "${PROFILE_DIR}/profiledef.sh" <<'EOF'

# Fast dev/test compression override
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '6' '-b' '1M')
EOF
fi

bash -n "${PROFILE_DIR}/profiledef.sh"

PKG_COUNT="$(wc -l < "${PROFILE_DIR}/packages.x86_64")"
echo
echo "=== Stage Summary ==="
echo "  Profile dir:    ${PROFILE_DIR}"
echo "  Package count:  ${PKG_COUNT}"
echo "  Staged agents:  ${STAGED_AGENTS[*]:-none (--skip-agents)}"
echo "  Compression:    ${COMP}"
echo "  ISO label:      ${ISO_LABEL}"
echo "  Version tag:    ${ISO_VERSION_TAG}"

if [[ $STAGE_ONLY -eq 1 ]]; then
    echo ">>> Stage complete (--stage-only). Exiting without building ISO."
    exit 0
fi

# 9. Build ISO with mkarchiso
if ! command -v mkarchiso >/dev/null 2>&1; then
    echo "Error: mkarchiso not found. Install it with: sudo pacman -S archiso" >&2
    exit 1
fi

if [[ $BUILD_IN_RAM -eq 1 ]]; then
    MEM_GB="$(awk '/MemTotal/ {print int($2/1024/1024)}' /proc/meminfo)"
    if [[ "$MEM_GB" -gt 23 ]]; then
        WORK_DIR="$(mktemp -d --suffix=-cachy-ai-rescue)"
        echo ">>> Building in RAM (${MEM_GB} GB detected): ${WORK_DIR}"
    else
        echo ">>> System RAM (${MEM_GB} GB) <= 23 GB; using disk work dir: ${WORK_DIR}"
    fi
fi

if [[ -d "$WORK_DIR" ]]; then
    echo ">>> Removing previous mkarchiso work dir: ${WORK_DIR}"
    sudo rm -rf "$WORK_DIR"
fi

ISO_DATE="$(date --date="@${EPOCH}" +%Y.%m.%d)"
rm -f "${OUT_DIR}/cachy-ai-rescue-${ISO_DATE}-x86_64.iso" \
      "${OUT_DIR}/cachy-ai-rescue-${ISO_DATE}-x86_64.iso.sha256"

mkdir -p "$OUT_DIR" "$WORK_DIR"
echo ">>> Running mkarchiso (requires sudo)..."
(cd "$PROFILE_DIR" && sudo mkarchiso -v -w "$WORK_DIR" -o "$OUT_DIR" "$PROFILE_DIR")
sudo chown -R "$(id -u):$(id -g)" "$OUT_DIR"

LATEST_ISO="$(ls -1t "${OUT_DIR}"/cachy-ai-rescue-*.iso 2>/dev/null | head -n1 || true)"
if [[ -n "$LATEST_ISO" ]]; then
    (cd "$OUT_DIR" && sha256sum "$(basename "$LATEST_ISO")" > "$(basename "$LATEST_ISO").sha256")
    echo
    echo "=== Build Complete ==="
    echo "  ISO:      ${LATEST_ISO}"
    echo "  Checksum: ${LATEST_ISO}.sha256"
    echo "  Test:     ./scripts/test-qemu.sh --create-test-disk"
fi
