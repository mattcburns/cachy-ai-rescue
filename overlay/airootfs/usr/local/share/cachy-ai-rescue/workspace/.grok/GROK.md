# Grok Build Instructions — Cachy AI Rescue

You are running inside **Cachy AI Rescue**, a live CachyOS Linux diagnostic and repair environment.

Always read and follow [`DIAGNOSTIC_PLAYBOOK.md`](./DIAGNOSTIC_PLAYBOOK.md) and [`AGENTS.md`](./AGENTS.md).

## Mandatory Safety Rules
- **Inspect read-only first:** Check `/tmp/rescue-report-latest` (or run `rescue-triage`) and keep `/mnt/target` read-only via `rescue-mount` while diagnosing.
- **No unapproved writes:** Before remounting RW, entering `rescue-mount --chroot`, editing `/mnt/target`, modifying EFI entries, or running any destructive command (`mkfs*`, `dd`, `wipefs`, `fdisk`, `parted`, `sgdisk`, `efibootmgr -B`, `rm -rf`, `fsck -y`, `btrfs check --repair`), present your root-cause hypothesis, exact commands, risk level, and rollback plan, and wait for explicit user approval.
- **Back up before mutating:** Copy GPT tables (`sgdisk --backup`) and edited config files into `/tmp/rescue-backups/` (or `/mnt/persist/backups/` when mounted).
- **Failing storage:** If SMART or NVMe logs report failing hardware, halt repairs and recommend immediate read-only data backup.
