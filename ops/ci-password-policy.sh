#!/usr/bin/env bash
# CI gate: the variant password policy (min 15 chars, symbol required) must hold
# in POST /api/admin/check-password and in ops/check-password.sh.
# Fails (exit 1) if any weak example passes or any strong example is rejected.
set -euo pipefail

[ $# -eq 1 ] || { echo "Usage: $(basename "$0") <base-url>" >&2; exit 2; }
url="${1%/}"
here="$(dirname "$0")"

weak=(
  "password"          # common
  "Short#Menu1"       # 11 chars < 15
  "Canteen#Menu26"    # 14 chars < 15
  "CanteenMenu2026xy" # no symbol
  "canteen#menu2026x" # no upper case
  "CANTEEN#MENU2026X" # no lower case
  "Canteen#MenuMenu"  # no digit
)
strong=(
  "Canteen#Menu2026x"
  "Besh-Barmak-15-Plov!"
  "Zautbek.Azamat_1144"
)

api_ok() {
  curl -sf -X POST "$url/api/admin/check-password" -H 'content-type: application/json' \
    -d "{\"password\": \"$1\"}" | python3 -c 'import json,sys; print(json.load(sys.stdin)["ok"])'
}

fail=0
for pw in "${weak[@]}"; do
  if [ "$(api_ok "$pw")" != "False" ]; then
    echo "FAIL endpoint accepted a weak password (${#pw} chars)"
    fail=1
  fi
  if printf '%s' "$pw" | "$here/check-password.sh" >/dev/null 2>&1; then
    echo "FAIL check-password.sh accepted a weak password (${#pw} chars)"
    fail=1
  fi
done
for pw in "${strong[@]}"; do
  if [ "$(api_ok "$pw")" != "True" ]; then
    echo "FAIL endpoint rejected a strong password (${#pw} chars)"
    fail=1
  fi
  if ! printf '%s' "$pw" | "$here/check-password.sh" >/dev/null 2>&1; then
    echo "FAIL check-password.sh rejected a strong password (${#pw} chars)"
    fail=1
  fi
done
if [ "$fail" -eq 0 ]; then
  echo "password policy gate: OK (${#weak[@]} weak rejected, ${#strong[@]} strong accepted)"
fi
exit "$fail"
