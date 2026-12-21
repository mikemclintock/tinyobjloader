#!/bin/sh
# Lean reference (spectralmtl) vs C (tests/spectral_dump): fixtures + N random files.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd); root=$(cd "$here/../.." && pwd)
n=${1:-500}; tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
lean="$here/.lake/build/bin/spectralmtl"
cbin="$tmp/spectral_dump"
${CC:-cc} -std=c11 -O1 -g -Wall -Wextra -Werror ${SAN:--fsanitize=address,undefined} \
  -I"$root/src" -o "$cbin" "$root/tests/spectral_dump.c" "$root/src/tobj_spectral.c" -lm
fail=0; ok=0
check() {
  "$lean" "$1" > "$tmp/l"; "$cbin" "$1" > "$tmp/c"
  if cmp -s "$tmp/l" "$tmp/c"; then ok=$((ok+1)); else
    echo "MISMATCH $1"; diff "$tmp/l" "$tmp/c" | head -10; fail=$((fail+1)); fi
}
for f in "$here"/tests/*.kv; do check "$f"; done
i=0; while [ $i -lt "$n" ]; do
  python3 "$here/tools/gen.py" $i > "$tmp/r.kv"; check "$tmp/r.kv"; i=$((i+1)); done
acc=$(for f in "$here"/tests/*.kv; do "$lean" "$f"; done | grep -c '^ok' || true)
echo "spectral differential: $ok identical, $fail mismatched ($acc accepted fixture materials)"
[ $fail -eq 0 ]
