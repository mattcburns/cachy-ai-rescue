# Cachy AI Rescue — Diagnostic Playbook

You are operating inside **Cachy AI Rescue**, a live bootable CachyOS Linux diagnostic and repair environment.

## Environment Map

| Path | Purpose |
| --- | --- |
| `/tmp/rescue-report-latest` | Symlink to the most recent `rescue-triage` read-only snapshot |
| `/mnt/target` | Mount point for the broken laptop's root filesystem (**read-only by default**) |
| `/tmp/rescue-backups` | Automatic GPT and config backups before any approved write |
| `/mnt/persist` | Optional USB persistence mount (`~/.gemini`, `~/.grok`, `~/rescue-logs`, backups) |
| `~/rescue-workspace` | Working directory containing this playbook and agent rules |

## Helper Commands

- `rescue-triage [--target <dir>]` — Collect non-destructive read-only hardware, SMART/NVMe, boot, network, and log diagnostics.
- `rescue-mount --scan` — List block devices, filesystems, LUKS containers, and likely root/EFI partitions.
- `rescue-mount --mount <dev> [--esp <dev>] [--subvol <name>]` — Mount target OS **read-only** (`ro,norecovery` on ext4/xfs; `ro` on btrfs/vfat/ntfs).
- `rescue-mount --remount-rw` — Prompts for `YES`, backs up GPT table, and remounts `/mnt/target` read-write.
- `rescue-mount --chroot` — Enters `cachy-chroot` (or `arch-chroot /mnt/target`); refuses if mounted read-only.
- `rescue-mount --umount` — Recursively unmounts `/mnt/target` and closes `/dev/mapper/rescue_target` if open.
- `rescue-persist --status | --mount | --umount` — Manage optional `RESCUE_PERSIST` USB partition.
- `rescue-update-agents [--agy] [--grok]` — Install or update `agy` and `grok` into `/usr/local/bin/`.

## Mandatory Safety Protocol

1. **Read-only inspection first.** Run `rescue-triage` (or inspect `/tmp/rescue-report-latest`) and inspect `/mnt/target` read-only before proposing any repair.
2. **Present a clear plan before any write.** State:
   - Root-cause hypothesis and supporting evidence (exact file/log lines).
   - Exact commands you plan to run.
   - Risk level (`low` / `medium` / `high`).
   - Rollback plan (which backup restores the prior state).
3. **Never run destructive mutations without explicit user approval.** Specifically stop and ask before:
   - `mkfs*`, `dd`, `wipefs`, `fdisk`, `parted`, `sgdisk` (except `--backup` / `-p`), `shred`, `btrfs check --repair`, `fsck -y`
   - `efibootmgr -B` or deleting EFI files
   - `rm -rf` on target OS paths
   - Remounting `/mnt/target` read-write (`rescue-mount --remount-rw` or `mount -o remount,rw`)
   - Package upgrades, kernel reinstalls, or bootloader reinstalls inside a chroot
4. **Back up before editing.** Always back up:
   - Partition tables: `sudo sgdisk --backup=/tmp/rescue-backups/<disk>-gpt.bak /dev/<disk>` (for GPT disks)
   - Config files before editing: copy `/mnt/target/etc/fstab`, `/mnt/target/etc/default/grub`, `/mnt/target/etc/mkinitcpio.conf`, etc. into `/tmp/rescue-backups/` (or `/mnt/persist/backups/`).

## Common Failure Playbooks

### 1. Unbootable Linux (GRUB / systemd-boot / initramfs / broken pacman)
- Inspect `/tmp/rescue-report-latest/boot.txt` and target `/etc/fstab`, `/etc/default/grub`, `/boot` contents, and `journalctl -D /mnt/target/var/log/journal`.
- Check for partial `pacman` updates (`pacman.log`, missing `/boot/vmlinuz-*` or `initramfs-*.img`, `/boot` full).
- After user approval + backups + RW remount:
  - Enter chroot via `rescue-mount --chroot`.
  - Rebuild initramfs (`mkinitcpio -P`) and/or bootloader (`grub-mkconfig -o /boot/grub/grub.cfg`, `bootctl update`, or `reinstall-kernels` / `sdboot-manage gen` on CachyOS).
  - Verify `efibootmgr -v` points to the valid EFI stub and exit cleanly.

### 2. Btrfs Snapshot Rollback
- List subvolumes read-only: `sudo btrfs subvolume list /mnt/target`.
- Inspect snapper/timeshift snapshots under `/mnt/target/@snapshots` or `.snapshots`.
- Never delete snapshots without approval; prefer booting into a working snapshot or carefully moving `@` to `@broken-<date>` before snapshotting the good snapshot to `@`.

### 3. LUKS / `/etc/fstab` / Mount Errors
- Compare `lsblk -f` / `blkid` UUIDs against `/mnt/target/etc/fstab` and `/mnt/target/etc/crypttab`.
- Check for missing USB/secondary drives lacking `nofail` or wrong Btrfs `subvol=` options.
- Verify crypttab keyfile paths and initramfs hooks (`encrypt` or `sd-encrypt`).

### 4. Full Root Partition
- Inspect disk usage read-only with `ncdu -x /mnt/target` or `du -xh --max-depth=2 /mnt/target`.
- Common culprits: `/var/cache/pacman/pkg`, `/var/log/journal`, runaway Btrfs snapshots, `/var/lib/docker`, `/tmp`.
- Present exact files/caches and byte sizes before deleting anything after RW remount approval.

### 5. NVMe / SSD SMART Failure
- Check `/tmp/rescue-report-latest/smart.txt` for media errors, critical warnings, reallocated sectors, or read-only lock mode.
- **If hardware failure is suspected:** stop repair attempts immediately, keep the disk read-only, and prioritize backing up user data (e.g., `rsync` or `ddrescue`) to another drive.

### 6. Wi-Fi / GPU Driver Regressions
- Compare `lspci -nnk` kernel driver bindings against `/mnt/target/var/log/pacman.log` and `dmesg-errors.txt`.
- Check for dkms build failures, mismatched kernel/nvidia modules, or missing firmware.
- Prefer booting the LTS kernel or downgrading the offending package inside chroot after approval.

### 7. Windows / Linux EFI Dual-Boot Repair
- Mount the ESP read-only and inspect `EFI/Microsoft`, `EFI/Linux`, `EFI/grub`, `EFI/systemd`, `EFI/BOOT`.
- Check `efibootmgr -v` order and `BootNext`.
- Back up the entire `EFI/` directory to `/tmp/rescue-backups/efi-backup/` before adding/modifying entries.
