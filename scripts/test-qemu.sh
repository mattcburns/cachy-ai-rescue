#!/usr/bin/env bash
# Boot Cachy AI Rescue ISO in QEMU/KVM with UEFI (OVMF).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${REPO_ROOT}/out"
BUILD_DIR="${REPO_ROOT}/build"

ISO_PATH=""
RAM_MB=6144
CPUS=4
DISK_PATH=""
CREATE_TEST_DISK=0
HEADLESS=0

usage() {
    cat <<'EOF'
Usage: test-qemu.sh [options]

Options:
  --iso <path>         Path to ISO (default: latest out/*.iso)
  --ram <MB>           Guest memory in MB (default: 6144)
  --cpus <N>           Guest vCPUs (default: 4)
  --disk <path>        Attach an existing virtual disk image
  --create-test-disk   Create/attach disposable 10 GB build/test-disk.qcow2
  --headless           Run without graphical display (-nographic)
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --iso)              ISO_PATH="${2:-}"; shift 2 ;;
        --ram)              RAM_MB="${2:-}"; shift 2 ;;
        --cpus)             CPUS="${2:-}"; shift 2 ;;
        --disk)             DISK_PATH="${2:-}"; shift 2 ;;
        --create-test-disk) CREATE_TEST_DISK=1; shift ;;
        --headless)         HEADLESS=1; shift ;;
        -h|--help)          usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
    echo "Error: qemu-system-x86_64 not found. Install with: sudo pacman -S qemu-full edk2-ovmf" >&2
    exit 1
fi

if [[ -z "$ISO_PATH" ]]; then
    ISO_PATH="$(ls -1t "${OUT_DIR}"/*.iso 2>/dev/null | head -n1 || true)"
fi
if [[ -z "$ISO_PATH" || ! -f "$ISO_PATH" ]]; then
    echo "Error: ISO file not found. Build one first with ./scripts/build-iso.sh or pass --iso <path>." >&2
    exit 1
fi

# Locate OVMF firmware
OVMF_CODE=""
OVMF_VARS_TEMPLATE=""
for pair in \
    "/usr/share/edk2/x64/OVMF_CODE.4m.fd:/usr/share/edk2/x64/OVMF_VARS.4m.fd" \
    "/usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd:/usr/share/edk2-ovmf/x64/OVMF_VARS.4m.fd" \
    "/usr/share/OVMF/OVMF_CODE.fd:/usr/share/OVMF/OVMF_VARS.fd"; do
    code="${pair%%:*}"
    vars="${pair##*:}"
    if [[ -f "$code" && -f "$vars" ]]; then
        OVMF_CODE="$code"
        OVMF_VARS_TEMPLATE="$vars"
        break
    fi
done

if [[ -z "$OVMF_CODE" ]]; then
    echo "Error: OVMF firmware not found. Install with: sudo pacman -S edk2-ovmf" >&2
    exit 1
fi

mkdir -p "$BUILD_DIR"
OVMF_VARS="${BUILD_DIR}/ovmf-vars.fd"
if [[ ! -f "$OVMF_VARS" ]]; then
    cp "$OVMF_VARS_TEMPLATE" "$OVMF_VARS"
fi

if [[ $CREATE_TEST_DISK -eq 1 && -z "$DISK_PATH" ]]; then
    DISK_PATH="${BUILD_DIR}/test-disk.qcow2"
    if [[ ! -f "$DISK_PATH" ]]; then
        echo ">>> Creating disposable 10 GB test disk: ${DISK_PATH}"
        qemu-img create -f qcow2 "$DISK_PATH" 10G
    fi
fi

QEMU_ARGS=(
    -name "Cachy AI Rescue"
    -machine q35
    -smp "$CPUS"
    -m "$RAM_MB"
    -drive "if=pflash,format=raw,readonly=on,file=${OVMF_CODE}"
    -drive "if=pflash,format=raw,file=${OVMF_VARS}"
    -cdrom "$ISO_PATH"
    -boot d
    -nic user,model=virtio-net-pci
    -rtc base=utc
)

if [[ -w /dev/kvm ]]; then
    QEMU_ARGS+=(-enable-kvm -cpu host)
    echo ">>> KVM acceleration enabled"
else
    echo ">>> Warning: /dev/kvm not writable; falling back to TCG emulation (slower)"
fi

if [[ -n "$DISK_PATH" ]]; then
    if [[ ! -f "$DISK_PATH" ]]; then
        echo "Error: disk image not found: ${DISK_PATH}" >&2
        exit 1
    fi
    QEMU_ARGS+=(-drive "file=${DISK_PATH},if=virtio,cache=writeback")
fi

if [[ $HEADLESS -eq 1 ]]; then
    QEMU_ARGS+=(-nographic)
else
    DISPLAY_HELP="$(qemu-system-x86_64 -display help 2>/dev/null || true)"

    if grep -qx 'gtk' <<< "$DISPLAY_HELP"; then
        QEMU_ARGS+=(-display gtk,gl=off,show-cursor=on)
    elif grep -qx 'sdl' <<< "$DISPLAY_HELP"; then
        QEMU_ARGS+=(-display sdl,show-cursor=on)
    else
        echo "Error: no graphical QEMU display backend found (gtk/sdl)." >&2
        echo "Install qemu-ui-gtk (or qemu-desktop), or pass --headless." >&2
        exit 1
    fi

    # Default to std VGA (avoids QEMU 11.2 virtio-vga segfault when virtio-gpu isn't present)
    QEMU_ARGS+=(-vga std -usb -device usb-tablet)
fi

echo ">>> Booting ${ISO_PATH} (${RAM_MB} MB RAM, ${CPUS} vCPUs)..."
exec qemu-system-x86_64 "${QEMU_ARGS[@]}"
