# Cachy AI Rescue

A reproducible **CachyOS-based KDE Plasma live diagnostic ISO** integrating **Antigravity CLI (`agy`)** and **Grok Build (`grok`)** with read-only-first safety guardrails, optional encrypted USB persistence, and a QEMU/UEFI test harness.

## Features

- **Modern CachyOS Base**: Overlay on upstream [`CachyOS/CachyOS-Live-ISO`](https://github.com/CachyOS/CachyOS-Live-ISO) for recent laptop hardware support (kernels, firmware, Wi-Fi, NVMe, GPU), KDE Plasma desktop, Firefox for OAuth login, `cachy-chroot`, and core recovery tools.
- **Pre-Bundled AI Coding/Diagnostic Agents**: Standalone glibc ELF binaries for `agy` (Antigravity CLI) and `grok` (Grok Build) staged directly into `/usr/local/bin/`, plus runtime `rescue-update-agents`.
- **Read-Only-First Safety Guardrails**:
  - `rescue-triage` captures a non-destructive hardware, storage, SMART, EFI, network, and log snapshot.
  - `rescue-mount` defaults to read-only mounts (`ro,norecovery` for ext4/xfs; `ro` for btrfs/vfat/ntfs), requires typing `YES` before RW mounts/remounts, and backs up GPT partition tables first.
  - Shared agent rules (`AGENTS.md`, `GEMINI.md`, `.grok/GROK.md`, `DIAGNOSTIC_PLAYBOOK.md`, and the `laptop-diagnostics` skill) enforce inspection and approval before mutation.
- **Optional Encrypted USB Persistence**: `rescue-persist` locates a `RESCUE_PERSIST` partition (LUKS or plain ext4) and symlinks `~/.gemini`, `~/.grok`, and `~/rescue-logs`.
- **QEMU/UEFI Test Harness**: Test builds safely against a disposable virtual disk before flashing to USB.

## Prerequisites

You are best off building on CachyOS or Arch Linux with at least 20–30 GB of free disk space.

```bash
# Required only for final mkarchiso ISO generation (not needed for --stage-only)
sudo pacman -S archiso grub syslinux

# Optional, for VM testing (QEMU + UEFI OVMF)
sudo pacman -S qemu-desktop edk2-ovmf
```

## Quickstart

```bash
cd cachy-ai-rescue

# 1. Validate scripts, package lists, and desktop entries
./scripts/validate.sh

# 2. Stage the profile without building an ISO (no sudo / mkarchiso required)
./scripts/build-iso.sh --stage-only --skip-agents

# 3. Full build (downloads agy & grok, stages overlay, runs sudo mkarchiso)
./scripts/build-iso.sh

# Other useful build flags:
./scripts/build-iso.sh --fast          # zstd compression (5-10x faster builds, ~10-20% larger ISO)
./scripts/build-iso.sh --comp xz       # Default xz compression (smallest ISO for releases)
./scripts/build-iso.sh --in-ram        # Build in tmpfs if system has >23 GB RAM
./scripts/build-iso.sh --skip-agents   # Build ISO without bundling agy/grok
./scripts/build-iso.sh --clean         # Wipe build/ and upstream cache before staging
./scripts/build-iso.sh --update-upstream

# 4. Boot the built ISO in QEMU/UEFI against a disposable 10 GB disk
./scripts/test-qemu.sh --create-test-disk
```

## Flashing to USB

Write the built ISO from `out/` to a USB drive using `dd` or copy it onto a [Ventoy](https://www.ventoy.net/) drive:

```bash
# Double-check /dev/sdX with lsblk before running!
sudo dd if=out/cachy-ai-rescue-*.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

### Optional Persistent Partition

Create a second partition on the rescue USB (or a separate drive) and format it with label `RESCUE_PERSIST` (LUKS-encrypted by default):

```bash
# Dry run first (default):
./scripts/create-persist-usb.sh /dev/sdX2

# Apply explicitly (prompts you to type FORMAT):
./scripts/create-persist-usb.sh --apply /dev/sdX2
```

Inside the live session, run `rescue-persist --mount` to unlock and link `~/.gemini`, `~/.grok`, and `~/rescue-logs`.

## In-ISO Commands

| Command | Purpose |
| --- | --- |
| `rescue-launcher` | Interactive dashboard (auto-started on desktop login) |
| `rescue-triage` | Non-destructive read-only system, storage, SMART, boot, network, and log snapshot |
| `rescue-mount` | Scan partitions, mount target OS **read-only** by default, or safely remount RW / chroot |
| `rescue-persist` | Mount/status/unmount optional `RESCUE_PERSIST` partition for auth & logs |
| `rescue-update-agents` | Install or update `agy` and `grok` into `/usr/local/bin/` at runtime |
| `agy` | Launch Antigravity CLI (run from `~/rescue-workspace`) |
| `grok` | Launch Grok Build CLI (run from `~/rescue-workspace`) |

## Repository Layout

- `packages/` — `extra.x86_64` additions and `remove.x86_64` exclusions over upstream `packages_desktop.x86_64`
- `overlay/airootfs/` — Custom scripts, MOTD, desktop entries, and canonical AI diagnostic workspace
- `scripts/` — Host build, agent staging, validation, QEMU testing, and persistence partition helpers
- `DESIGN.md` — Architecture, safety model, and phased roadmap
