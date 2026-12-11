#!/usr/bin/env bash
# Part A: key-based signing, negative cases, SBOM extraction and tamper tests.
# Usage: ZARF=/path/to/zarf scripts/part-a.sh      (needs zstd, tar)
# Writes work/partA-results.md. Every row is the real output of the command shown.
set -uo pipefail
: "${ZARF:?set ZARF}"
export COSIGN_PASSWORD="${COSIGN_PASSWORD:-throwaway-test-password}"   # throwaway key, test only
ROOT=$(pwd); W="$ROOT/work"; rm -rf "$W"; mkdir -p "$W/signed"
OUT="$W/partA-results.md"
printf '| # | Test | Command | Exit | Output (first 12 lines) |\n|---|---|---|---|---|\n' > "$OUT"
n=0
row() { # title, exit, output, cmd...
  n=$((n+1)); local t="$1" c="$2" o="$3"; shift 3
  o=$(printf '%s' "$o" | sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g' | head -12 | sed 's/|/\\|/g' | tr '\n' '~' | sed 's/~/<br>/g')
  printf '| %s | %s | `%s` | %s | %s |\n' "$n" "$t" "$*" "$c" "$o" >> "$OUT"
}
run() { # title, cmd...  (each command is bounded by timeout)
  local t="$1"; shift
  echo "=== $t"; local o c
  o=$(timeout 120 "$@" 2>&1 </dev/null); c=$?; echo "$o"; echo "exit=$c"
  row "$t" "$c" "$o" "$@"
}

"$ZARF" version | tee "$W/zarf-version.txt"
cd "$W"
run "create package" "$ZARF" package create "$ROOT/pkg" --confirm
PKG=$(ls "$W"/zarf-package-*.tar.zst | head -n1); NAME=$(basename "$PKG"); echo "tarball: $NAME"

# Finding from run 1: `zarf tools gen-key` prompts on a TTY and ignores COSIGN_PASSWORD. Run 2 hung with script(1). Use a pty driver with a timeout.
# The pty driver sometimes waits forever for the terminal reply, so retry up to 3 times.
for try in 1 2 3; do
  rm -f cosign.key cosign.pub
  run "generate key pair (password via pty), attempt $try" timeout 90 python3 "$ROOT/scripts/genkey.py" "$ZARF" "$COSIGN_PASSWORD"
  [ -f cosign.key ] && break
done
[ -f cosign.key ] || { echo "FATAL: no key generated, stopping"; cat "$OUT"; exit 1; }
ls -l cosign.key cosign.pub

run "sign with key" "$ZARF" package sign "$PKG" --signing-key ./cosign.key --output ./signed --confirm
SIGNED="$W/signed/$NAME"; ls -l signed

run "verify signed + correct key (expect pass)" "$ZARF" package verify "$SIGNED" --key ./cosign.pub
run "verify UNSIGNED original with key (expect fail)" "$ZARF" package verify "$PKG" --key ./cosign.pub
run "verify signed with NO key (record behavior)" "$ZARF" package verify "$SIGNED"

run "extract SBOM" "$ZARF" package inspect sbom "$SIGNED" --output ./sbom
echo "--- sbom files"; find sbom -type f | head -20

# Tamper tests: unpack, change, repack, verify
tamper() { # label, mutator
  local label="$1" mut="$2" d="$W/tamper-$1"; rm -rf "$d"; mkdir -p "$d/x"
  zstd -d -c "$SIGNED" | tar -xf - -C "$d/x"
  (cd "$d/x" && eval "$mut")
  (cd "$d/x" && tar -cf - .) | zstd -q -o "$d/$NAME"
  run "tamper $label then verify (expect fail)" "$ZARF" package verify "$d/$NAME" --key ./cosign.pub
}
echo "--- archive top level"; zstd -d -c "$SIGNED" | tar -tf - | head -30
tamper A-file 'f=$(awk "NR==1{print \$2}" checksums.txt 2>/dev/null); echo "tampering: $f"; echo x >> "$f"'
tamper B-zarfyaml 'sed -i "0,/release-proof/s//release-proof-x/" zarf.yaml'
tamper C-nobundle 'rm -f zarf.bundle.sig'

echo; echo "RESULTS: $OUT"; cat "$OUT"
