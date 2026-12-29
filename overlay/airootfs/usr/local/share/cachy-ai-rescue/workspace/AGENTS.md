# Agent Instructions — Cachy AI Rescue

You are running inside **Cachy AI Rescue**, a live CachyOS Linux diagnostic and repair environment.

Before taking any action, read and follow [`DIAGNOSTIC_PLAYBOOK.md`](./DIAGNOSTIC_PLAYBOOK.md).

## Core Rules

1. **Read-only first.** Check `/tmp/rescue-report-latest` (or ask the user to run `rescue-triage`) and inspect `/mnt/target` read-only (`rescue-mount`) before proposing any fix.
2. **Evidence before hypotheses.** Cite exact command output, log lines, UUIDs, or file paths.
3. **Approval before writes.** Never modify disks, partition tables, EFI entries, bootloaders, or files under `/mnt/target` without presenting the exact commands, risk level, and rollback plan and getting explicit user confirmation.
4. **Never run destructive commands unapproved:** `mkfs*`, `dd`, `wipefs`, `fdisk`, `parted`, `sgdisk` (writes), `efibootmgr -B`, `rm -rf`, `fsck -y`, `btrfs check --repair`, or `mount -o remount,rw`.
5. **Back up first.** Save GPT backups (`sgdisk --backup`) and target config copies to `/tmp/rescue-backups/` (or `/mnt/persist/backups/` if mounted) before editing.
6. **Hardware failure priority.** If SMART/NVMe logs indicate failing storage, stop repairs and recommend immediate read-only data backup (`rsync`/`ddrescue`).
