#!/usr/bin/env bash
# Check a password against the variant policy before it is set anywhere
# (database roles, Secrets Manager). Same rules as POST /api/admin/check-password.
# Variant: password_min_length=15, password_require_symbol=yes.
# The password is read from stdin so it never appears in the process list or shell history.
set -euo pipefail

MIN_LENGTH="${PASSWORD_MIN_LENGTH:-15}"
REQUIRE_SYMBOL="${PASSWORD_REQUIRE_SYMBOL:-yes}"

usage() {
  echo "Usage: printf '%s' \"\$PW\" | $(basename "$0")   (exit 0 = passes, 1 = rejected, 2 = usage)" >&2
  exit 2
}
[ $# -eq 0 ] || usage
[ ! -t 0 ] || usage

IFS= read -r pw || true
reasons=()
[ "${#pw}" -ge "$MIN_LENGTH" ] || reasons+=("shorter than $MIN_LENGTH")
[[ "$pw" =~ [A-Z] ]] || reasons+=("no upper-case letter")
[[ "$pw" =~ [a-z] ]] || reasons+=("no lower-case letter")
[[ "$pw" =~ [0-9] ]] || reasons+=("no digit")
if [ "$REQUIRE_SYMBOL" = "yes" ] && ! [[ "$pw" =~ [[:punct:]] ]]; then
  reasons+=("no symbol")
fi

if [ "${#reasons[@]}" -eq 0 ]; then
  echo "password policy: OK"
else
  echo "password policy: REJECTED (${reasons[*]})" >&2
  exit 1
fi
