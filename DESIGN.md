# Cachy AI Rescue — Architecture & Design

## 1. Goals

1. Provide a fast, modern, bootable Linux rescue environment capable of handling recent laptop hardware (Wi-Fi 6E/7, NVMe, modern AMD/Intel/NVIDIA GPUs, Btrfs/LUKS).
2. Bundle both **Antigravity CLI (`agy`)** and **Grok Build (`grok`)** ready to run alongside a lightweight KDE Plasma desktop (for graphical Wi-Fi setup, browser OAuth sign-in, and GParted/Partition Manager).
3. Enforce a **read-only-first, human-in-the-loop safety model** so an AI agent with root access never silently corrupts disks, partitions, or bootloaders.
4. Keep the repository minimal and maintainable by applying a clean **overlay** on top of upstream `CachyOS/CachyOS-Live-ISO`.

## 2. Base OS Strategy

We use an **overlay pattern** against upstream [`CachyOS/CachyOS-Live-ISO`](https://github.com/CachyOS/CachyOS-Live-ISO) (`archiso/` directory):

- Upstream is cloned shallowly into `upstream/CachyOS-Live-ISO` (gitignored).
- During staging, `scripts/build-iso.sh` copies `upstream/.../archiso/` to `build/profile/`, merges `packages/extra.x86_64`, removes `packages/remove.x86_64`, overlays `overlay/airootfs/`, optionally injects staged AI binaries, and patches `profiledef.sh` cleanly using `file_permissions+=()`.
- We do **not** fork upstream files or mutate host `/usr/bin/mkarchiso`.

### Compatibility Note: `x86-64` vs `x86-64-v3`

CachyOS optimizes many packages for `x86-64-v3`/`v4` (Haswell+/Zen+). That works great for modern laptops (~2015+). If rescuing older pre-AVX2 hardware becomes a requirement, switch the upstream mirror/pacman config in a future profile to baseline `x86-64` repositories.

## 3. Boot-to-Repair Workflow

```mermaid
flowchart TD
    Boot["Boot Cachy AI Rescue ISO (UEFI / BIOS)"] --> Desktop["KDE Plasma Live Desktop"]
    Desktop --> Launcher["Autostart: rescue-launcher"]
    Launcher --> Net["Connect Network (Wi-Fi / Ethernet / USB Tether)"]
    Net --> Persist["Optional: rescue-persist --mount (LUKS or ext4)"]
    Persist --> Triage["Run rescue-triage (read-only snapshot)"]
    Triage --> Mount["Run rescue-mount (mounts /mnt/target RO)"]
    Mount --> Agent["Launch agy or grok in ~/rescue-workspace"]
    Agent --> Review["Agent inspects logs & proposes repair plan"]
    Review --> Approve{"User approves write?"}
    Approve -- No --> Agent
    Approve -- Yes --> Backup["Backup GPT + target configs, remount RW"]
    Backup --> Repair["Apply targeted fix (optional cachy-chroot)"]
    Repair --> Verify["Verify fix, unmount cleanly, reboot"]
```

## 4. Safety Model

1. **Read-Only Triage (`rescue-triage`)**: Collects system, PCI/USB, block layout, SMART/NVMe health, EFI boot entries, network state, `dmesg` warnings/errors, sensors, and (when `/mnt/target` is mounted) target OS metadata and recent journal errors into `/tmp/rescue-report-<timestamp>/` (or `/mnt/persist/rescue-logs/`).
2. **Read-Only Default Mount (`rescue-mount`)**:
   - Auto-detects LUKS (`crypto_LUKS`) and Btrfs `@` subvolumes.
   - Mounts ext4/xfs with `ro,norecovery` and btrfs/vfat/ntfs with `ro` by default so dirty journals aren't replayed unexpectedly.
   - Requires explicit `--rw` or `--remount-rw` plus typing `YES`.
   - Runs `sgdisk --backup` on the parent disk into `/tmp/rescue-backups/` before switching to read-write.
   - Refuses `--chroot` while `/mnt/target` is read-only.
3. **Shared Agent Instructions**:
   - Canonical workspace lives at `/usr/local/share/cachy-ai-rescue/workspace/` and is copied to `/etc/skel/rescue-workspace/` at build time (and synced to `~/rescue-workspace/` by `rescue-launcher` if absent).
   - Contains `DIAGNOSTIC_PLAYBOOK.md`, `AGENTS.md`, `GEMINI.md`, `.grok/GROK.md`, and `.gemini/skills/laptop-diagnostics/SKILL.md` so both agents follow identical read-only-first, backup-before-write rules.

## 5. AI Agent Bundling

Both `agy` and `grok` ship as standalone glibc Linux `x86_64` binaries:

- **Antigravity CLI (`agy`)**: Installed via `https://antigravity.google/cli/install.sh` with `--dir` into a temp directory, verified with `--version`, and copied to `/usr/local/bin/agy`.
- **Grok Build (`grok`)**: Installed via `https://x.ai/cli/install.sh` with isolated `HOME` and `GROK_BIN_DIR`.
  - **Important pitfall handled**: Grok's installer creates a symlink from `$GROK_BIN_DIR/grok` to `$HOME/.grok/downloads/grok-linux-x86_64`. Both `scripts/fetch-ai-agents.sh` and `overlay/airootfs/usr/local/bin/rescue-update-agents` resolve the real binary with `readlink -f` before copying it into `/usr/local/bin/grok`, preventing dangling symlinks in the live ISO.
- Shell completions for bash/zsh/fish are generated and staged when available.
- Agents can also be updated or installed on the fly via `rescue-update-agents` if built with `--skip-agents` or when a newer release drops.

## 6. Connectivity & Auth Persistence

- **Connectivity**: Upstream includes `linux-firmware`, `NetworkManager`, `plasma-nm`, `wpa_supplicant`, `iwd`, `ModemManager`, and `usbmuxd` (iPhone USB tethering). Android USB tethering works via kernel RNDIS/NCM drivers.
- **OAuth**: Firefox is included in the upstream desktop image for browser-based sign-in flows.
- **Persistence**: Read-only live media discards tokens on reboot. `rescue-persist` searches for a partition labeled `RESCUE_PERSIST` (supporting LUKS or plain ext4), mounts it at `/mnt/persist`, migrates any existing `~/.gemini`, `~/.grok`, and `~/rescue-logs`, and symlinks them into `/mnt/persist/`.

## 7. Phased Roadmap

### v1 — MVP (This Scaffold)
- Overlay build pipeline against `CachyOS/CachyOS-Live-ISO`.
- Pre-staged `agy` + `grok` standalone binaries and runtime updater.
- Read-only-first `rescue-triage`, `rescue-mount`, `rescue-persist`, and `rescue-launcher`.
- Shared diagnostic playbook and Antigravity `laptop-diagnostics` skill.
- Validation script and QEMU/UEFI test harness.

### v2 — Automated Test Scenarios
- Disposable QEMU disk fixtures representing real laptop failures (broken `/etc/fstab`, corrupted GRUB config, full root, missing initramfs).
- Headless smoke test booting the ISO in QEMU and checking expected services, tools, and read-only mount behavior.

### v3 — Optional Extensions
- Containerized / GitHub Actions ISO builder for reproducible releases.
- Optional offline fallback (local small model via `llama.cpp` / Ollama) for air-gapped hardware triage.
- Read-only bootable `systemd-boot` option and custom Plymouth splash/theme.
