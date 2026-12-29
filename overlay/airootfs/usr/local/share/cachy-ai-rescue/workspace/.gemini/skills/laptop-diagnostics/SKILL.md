---
name: laptop-diagnostics
description: Structured read-only-first laptop triage, target-OS inspection, safe backup-before-write repair, and post-repair verification inside Cachy AI Rescue.
---

# Laptop Diagnostics Skill

Use this workflow when diagnosing or repairing a laptop from the **Cachy AI Rescue** live environment. Always adhere to `DIAGNOSTIC_PLAYBOOK.md`.

## Phase 1: Structured Read-Only Triage
1. Check whether `/tmp/rescue-report-latest/SUMMARY.md` already exists and is recent.
2. If not (or if hardware/mount state changed), run `rescue-triage` (non-destructive, read-only).
3. Review:
   - `SUMMARY.md` for overview and detected issues
   - `storage.txt` and `smart.txt` for disk health, partitions, LUKS, and Btrfs/ext4 layout
   - `boot.txt` for UEFI/BIOS mode, `efibootmgr -v`, and mounts
   - `dmesg-errors.txt` for kernel panics, I/O errors, GPU/Wi-Fi firmware errors
   - `network.txt` and `sensors.txt` for connectivity and thermal anomalies
4. **Stop immediately** and recommend read-only backup (`rsync` or `ddrescue`) if `smart.txt` or `dmesg-errors.txt` shows imminent disk failure or media errors.

## Phase 2: Read-Only Target OS Inspection
1. Run `rescue-mount --scan` to identify the OS root and EFI partitions.
2. Ask the user to mount the target **read-only** via `rescue-mount --mount <device> [--esp <esp>]` (or unlock LUKS interactively).
3. Re-run `rescue-triage --target /mnt/target` (or read `/mnt/target/etc/os-release`, `etc/fstab`, `etc/crypttab`, `etc/default/grub`, `var/log/pacman.log`, and `journalctl -D /mnt/target/var/log/journal -p err -n 100 --no-pager`).
4. Cross-check UUIDs, subvolumes, kernel/initramfs pairs in `/boot`, and EFI boot entries.

## Phase 3: Repair Proposal (Human Approval Gate)
Before ANY write, present:
- **Evidence**: Exact log lines, UUIDs, or file contents supporting the diagnosis.
- **Root Cause**: Clear explanation of why the laptop is failing.
- **Exact Commands**: Copy-pasteable commands to fix it (no wildcards or vague steps).
- **Risk Level**: `low` / `medium` / `high`.
- **Backup & Rollback Plan**: Exact backup location and how to revert.

Wait for explicit user confirmation before proceeding.

## Phase 4: Backup-Before-Write Repair
1. Determine backup directory: `/mnt/persist/backups` if `/mnt/persist` is mounted, else `/tmp/rescue-backups`.
2. Ensure the user has remounted RW via `rescue-mount --remount-rw` (which prompts for `YES` and saves a GPT backup).
3. Copy every config file you plan to edit (e.g., `fstab`, `crypttab`, `default/grub`, `mkinitcpio.conf`, or `EFI/`) into the backup directory with a timestamp.
4. Apply the minimal targeted change (using `rescue-mount --chroot` when rebuilding initramfs, GRUB, systemd-boot, or repairing packages).

## Phase 5: Post-Repair Verification
1. Verify modified configs syntax/UUIDs (e.g., `findmnt --verify --tab-file /mnt/target/etc/fstab` if applicable, checking `/boot/vmlinuz-*` and `initramfs-*`, and checking `efibootmgr -v`).
2. Confirm no unexpected errors were printed.
3. Remind the user to exit any chroot, run `sync`, and cleanly unmount via `rescue-mount --umount` before rebooting.
