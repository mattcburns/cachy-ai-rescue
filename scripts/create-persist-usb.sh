#!/usr/bin/env bash
# Safely format a USB partition as RESCUE_PERSIST (LUKS by default, or plain ext4).

set -euo pipefail

APPLY=0
MODE="luks"
LABEL="RESCUE_PERSIST"
TARGET=""

usage() {
    cat <<'EOF'
Usage: create-persist-usb.sh [options] <partition>

Safely prepare a USB partition for Cachy AI Rescue persistence (LABEL=RESCUE_PERSIST).
Defaults to dry-run mode — nothing is modified unless --apply is passed and you type FORMAT.

Options:
  --luks       Encrypt partition with LUKS2 + ext4 inside (default)
  --plain      Format as unencrypted ext4
  --apply      Actually format the partition (prompts for FORMAT confirmation)
  -h, --help   Show this help message

Example:
  ./scripts/create-persist-usb.sh /dev/sdX2
  ./scripts/create-persist-usb.sh --apply /dev/sdX2
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --luks)    MODE="luks"; shift ;;
        --plain)   MODE="plain"; shift ;;
        --apply)   APPLY=1; shift ;;
        -h|--help) usage; exit 0 ;;
        -*)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
        *)
            if [[ -z "$TARGET" ]]; then
                TARGET="$1"
                shift
            else
                echo "Unexpected argument: $1" >&2
                exit 1
            fi
            ;;
    esac
done

if [[ -z "$TARGET" ]]; then
    usage >&2
    exit 1
fi

if [[ ! -b "$TARGET" ]]; then
    echo "Error: '$TARGET' is not a block device." >&2
    exit 1
fi

DEV_TYPE="$(lsblk -no TYPE "$TARGET" 2>/dev/null | head -n1 || true)"
if [[ "$DEV_TYPE" != "part" ]]; then
    echo "Error: '$TARGET' has type '${DEV_TYPE:-unknown}', expected a partition ('part')." >&2
    echo "Refusing to format a whole disk." >&2
    exit 1
fi

# Refuse mounted partitions
if lsblk -no MOUNTPOINTS "$TARGET" | grep -q '[^[:space:]]'; then
    echo "Error: '$TARGET' is currently mounted. Unmount it first." >&2
    exit 1
fi

# Refuse host root disk
ROOT_SRC="$(findmnt -no SOURCE / | sed 's/\[.*\]$//')"
ROOT_PK="$(lsblk -sno PKNAME "$ROOT_SRC" 2>/dev/null | tail -n1 || true)"
TARGET_PK="$(lsblk -no PKNAME "$TARGET" 2>/dev/null | head -n1 || true)"
if [[ -n "$ROOT_PK" && -n "$TARGET_PK" && "$ROOT_PK" == "$TARGET_PK" ]]; then
    echo "Error: '$TARGET' is on the same physical disk as host root (/). Refusing!" >&2
    exit 1
fi

echo "=== Persistence Partition Plan ==="
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL,TRAN "$TARGET"
echo
echo "  Device: ${TARGET}"
echo "  Mode:   ${MODE}"
echo "  Label:  ${LABEL}"
echo

if [[ $APPLY -eq 0 ]]; then
    echo "DRY RUN ONLY — no changes were made."
    echo "Re-run with --apply to format ${TARGET}."
    exit 0
fi

read -r -p "ALL DATA ON ${TARGET} WILL BE ERASED. Type FORMAT to proceed: " confirm
if [[ "$confirm" != "FORMAT" ]]; then
    echo "Aborted."
    exit 1
fi

if [[ "$MODE" == "luks" ]]; then
    echo ">>> Creating LUKS2 container on ${TARGET}..."
    sudo cryptsetup luksFormat --type luks2 --label "$LABEL" "$TARGET"
    echo ">>> Opening LUKS container..."
    sudo cryptsetup open "$TARGET" rescue_persist_init
    echo ">>> Formatting ext4 inside /dev/mapper/rescue_persist_init..."
    sudo mkfs.ext4 -L "$LABEL" /dev/mapper/rescue_persist_init
    sudo cryptsetup close rescue_persist_init
else
    echo ">>> Formatting plain ext4 on ${TARGET}..."
    sudo mkfs.ext4 -L "$LABEL" "$TARGET"
fi

echo "Done! Partition ${TARGET} is ready for 'rescue-persist --mount'."
