#!/usr/bin/env bash
# Validate scripts, package lists, desktop entries, and permissions.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ERRORS=0

fail() {
    echo "FAIL: $*" >&2
    ERRORS=$((ERRORS + 1))
}

pass() {
    echo "OK:   $*"
}

echo ">>> Checking shell scripts (syntax + executable bit)..."
SCRIPT_LIST=()
while IFS= read -r -d '' f; do
    SCRIPT_LIST+=("$f")
done < <(find "${REPO_ROOT}/scripts" "${REPO_ROOT}/overlay/airootfs/usr/local/bin" -maxdepth 1 -type f -print0 | sort -z)

if [[ ${#SCRIPT_LIST[@]} -eq 0 ]]; then
    fail "No scripts found to validate"
fi

for f in "${SCRIPT_LIST[@]}"; do
    rel="${f#"${REPO_ROOT}/"}"
    if bash -n "$f"; then
        pass "bash -n $rel"
    else
        fail "Syntax error in $rel"
    fi
    if [[ -x "$f" ]]; then
        pass "executable $rel"
    else
        fail "Not executable: $rel"
    fi
done

if command -v shellcheck >/dev/null 2>&1; then
    echo ">>> Running shellcheck (informational)..."
    shellcheck -S warning "${SCRIPT_LIST[@]}" || echo "WARN: shellcheck reported warnings above"
else
    echo "INFO: shellcheck not installed; skipping"
fi

echo ">>> Checking package lists..."
for pkgfile in "${REPO_ROOT}/packages/"*.x86_64; do
    rel="${pkgfile#"${REPO_ROOT}/"}"
    lineno=0
    bad=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        cleaned="$(printf '%s' "$line" | sed -e 's/#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        [[ -z "$cleaned" ]] && continue
        if [[ ! "$cleaned" =~ ^[a-z0-9@._+-]+$ ]]; then
            fail "Invalid package name '${cleaned}' in ${rel}:${lineno}"
            bad=1
        fi
    done < "$pkgfile"
    [[ $bad -eq 0 ]] && pass "package list $rel"
done

echo ">>> Checking .desktop entries..."
while IFS= read -r -d '' df; do
    rel="${df#"${REPO_ROOT}/"}"
    ok=1
    for key in '[Desktop Entry]' '^Name=' '^Exec=' '^Type=Application$'; do
        if [[ "$key" == '[Desktop Entry]' ]]; then
            grep -qxF "$key" "$df" || { fail "Missing '${key}' in ${rel}"; ok=0; }
        else
            grep -qE "$key" "$df" || { fail "Missing pattern '${key}' in ${rel}"; ok=0; }
        fi
    done
    [[ $ok -eq 1 ]] && pass "desktop entry $rel"
done < <(find "${REPO_ROOT}/overlay" -name '*.desktop' -type f -print0 | sort -z)

echo ">>> Checking skill frontmatter..."
SKILL_FILE="${REPO_ROOT}/overlay/airootfs/usr/local/share/cachy-ai-rescue/workspace/.gemini/skills/laptop-diagnostics/SKILL.md"
if [[ -f "$SKILL_FILE" ]] && grep -q '^name: laptop-diagnostics$' "$SKILL_FILE" && grep -q '^description:' "$SKILL_FILE"; then
    pass "laptop-diagnostics SKILL.md frontmatter"
else
    fail "Missing or invalid frontmatter in laptop-diagnostics SKILL.md"
fi

echo
if [[ $ERRORS -gt 0 ]]; then
    echo "Validation failed with ${ERRORS} error(s)." >&2
    exit 1
fi
echo "Validation passed with 0 errors."
