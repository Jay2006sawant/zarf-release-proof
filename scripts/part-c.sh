#!/usr/bin/env bash
# Part C: consumer pull + offline verification + failure cases.
# Usage: ZARF=$(which zarf) OWNER=jay2006sawant REPO_ID=Jay2006sawant/zarf-release-proof TAG=0.1.0 scripts/part-c.sh
# Needs docker, zstd, tar. Writes work-c/partC-results.md; every row is real output.
set -uo pipefail
: "${ZARF:?}"; : "${OWNER:?}"; : "${REPO_ID:?}"; : "${TAG:?}"
ISSUER=https://token.actions.githubusercontent.com
IDRE="^https://github.com/${REPO_ID}/\\.github/workflows/release\\.yml@refs/tags/.*\$"
ROOT=$(pwd); W="$ROOT/work-c"; rm -rf "$W"; mkdir -p "$W/kit/cases" "$W/consumer"
OUT="$W/partC-results.md"
printf '| # | Test | Where | Exit | Output (first 6 lines, ANSI stripped) |\n|---|---|---|---|---|\n' > "$OUT"
n=0
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
row() { n=$((n+1)); local o; o=$(printf '%s' "$3" | strip | head -6 | cut -c1-260 | sed 's/|/\\|/g' | tr '\n' '~' | sed 's/~/<br>/g'); printf '| %s | %s | %s | %s | %s |\n' "$n" "$1" "$4" "$2" "$o" >> "$OUT"; }
host() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 180 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip; echo "exit=$c"; row "$t" "$c" "$o" "host(network)"; return 0; }
# nonet NAME KITDIR CMD...  -> runs inside a container with NO network
nonet() { local t="$1" kit="$2"; shift 2; echo "=== $t"; local o c
  o=$(timeout 180 docker run --rm --network none -v "$kit:/kit:ro" -e HOME=/tmp -w /tmp debian:stable-slim sh -c "$*" 2>&1 </dev/null); c=$?
  echo "$o" | strip; echo "exit=$c"; row "$t" "$c" "$o" "container --network none"; return 0; }

"$ZARF" version
docker pull -q debian:stable-slim >/dev/null

# 1. consumer pull (anonymous; fails if the package is still private)
cd "$W/consumer"
host "pull from ghcr (as currently authenticated)" "$ZARF" package pull "oci://ghcr.io/${OWNER}/packages/release-proof:${TAG}"
PKG=$(ls "$W"/consumer/zarf-package-*.tar.zst 2>/dev/null | head -n1)
[ -n "$PKG" ] || { echo "FATAL: pull produced no tarball"; cat "$OUT"; exit 1; }
NAME=$(basename "$PKG")
host "online verify, pinned identity (baseline)" "$ZARF" package verify "$PKG" --certificate-identity-regexp "$IDRE" --certificate-oidc-issuer "$ISSUER"

# 2. build the kit
K="$W/kit"; cp "$PKG" "$K/$NAME"; cp "$ZARF" "$K/zarf"; chmod +x "$K/zarf"
printf '%s\n%s\n' "$IDRE" "$ISSUER" > "$K/IDENTITY.txt"
host "create trusted root for kit" "$ZARF" tools trusted-root create --with-default-services --out "$K/trusted_root.json"
ls -l "$K" > "$W/kit-listing.txt"; cat "$W/kit-listing.txt"

# 3. prove no network, then verify offline
nonet "confirm container has no network" "$K" 'getent hosts github.com && echo NETWORK-UP || echo NO-NETWORK'
V='/kit/zarf package verify /kit/'"$NAME"' --certificate-identity-regexp "$(sed -n 1p /kit/IDENTITY.txt)" --certificate-oidc-issuer "$(sed -n 2p /kit/IDENTITY.txt)"'
nonet "OFFLINE verify, explicit --trusted-root" "$K" "$V --trusted-root /kit/trusted_root.json"
nonet "OFFLINE verify, embedded trust root (no flag)" "$K" "$V"

# 4. failure cases (each in its own kit dir, offline)
mk() { local d="$W/cases/$1"; mkdir -p "$d"; cp "$K/zarf" "$K/IDENTITY.txt" "$K/trusted_root.json" "$d/"; echo "$d"; }
repack() { local d="$1" mut="$2" t; t=$(mktemp -d); mkdir "$t/x"; zstd -d -c "$K/$NAME" | tar -xf - -C "$t/x"; (cd "$t/x" && eval "$mut"); (cd "$t/x" && tar -cf - .) | zstd -q -o "$d/$NAME"; rm -rf "$t"; }
d=$(mk tamper-file);  repack "$d" 'echo x >> images/oci-layout'; nonet "OFFLINE tampered file in checksums.txt" "$d" "$V"
d=$(mk tamper-def);   repack "$d" 'sed -i "0,/release-proof/s//release-proof-x/" zarf.yaml'; nonet "OFFLINE tampered zarf.yaml" "$d" "$V"
d=$(mk no-bundle);    repack "$d" 'rm -f zarf.bundle.sig'; nonet "OFFLINE missing zarf.bundle.sig (identity flags given)" "$d" "$V"
d=$(mk wrong-id);     cp "$K/$NAME" "$d/"; nonet "OFFLINE wrong identity" "$d" '/kit/zarf package verify /kit/'"$NAME"' --certificate-identity-regexp "^https://github.com/someone-else/other/.*$" --certificate-oidc-issuer "$(sed -n 2p /kit/IDENTITY.txt)"'
d=$(mk bad-root);     cp "$K/$NAME" "$d/"; echo '{}' > "$d/trusted_root.json"; nonet "OFFLINE bad trust root ({})" "$d" "$V --trusted-root /kit/trusted_root.json"
d=$(mk no-id-flags);  cp "$K/$NAME" "$d/"; nonet "OFFLINE no identity flags" "$d" '/kit/zarf package verify /kit/'"$NAME"

echo; echo "RESULTS: $OUT"; cat "$OUT"
