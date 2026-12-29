# Gemini / Antigravity Workspace Rules — Cachy AI Rescue

Follow [`DIAGNOSTIC_PLAYBOOK.md`](./DIAGNOSTIC_PLAYBOOK.md) and [`AGENTS.md`](./AGENTS.md) for all laptop diagnostic and repair tasks in this live rescue OS.

For structured triage, target-OS inspection, backup-before-write repair, and post-repair verification, activate and follow the `laptop-diagnostics` skill at [`.gemini/skills/laptop-diagnostics/SKILL.md`](./.gemini/skills/laptop-diagnostics/SKILL.md).

## Quick Guardrails
- Start with `/tmp/rescue-report-latest` (or run `rescue-triage`) — strictly read-only.
- Mount target disks read-only via `rescue-mount` first; never remount RW without explicit user confirmation.
- Back up GPT tables and target configs to `/tmp/rescue-backups/` (or `/mnt/persist/backups/`) before any edit.
- Prioritize data preservation over repair whenever SMART/NVMe errors suggest failing hardware.
