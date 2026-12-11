#!/usr/bin/env bash
# Re-run the key tests on a newer Zarf and check the default init package the way the docs describe.
# Usage: ZARF=$(which zarf) scripts/compat.sh        (needs zstd, tar, python3)
set -uo pipefail
: "${ZARF:?}"
ISSUER=https://token.actions.githubusercontent.com
RE_DOCS='^https://github.com/zarf-dev/zarf/\.github/workflows/release\.yml@refs/tags/.*$'
RE_V1B='^https://github.com/zarf-dev/zarf/\.github/workflows/publish-v1beta1-init-package\.yml@.*$'
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
step() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 300 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip | tail -25; echo "exit=$c"; return 0; }
echo "### zarf version"; "$ZARF" version
ROOT=$(pwd); W="$ROOT/work-compat"; rm -rf "$W"; mkdir -p "$W"; cd "$W"

echo "### Part 1: key-based and tamper tests on this Zarf version"
( cd "$ROOT" && ZARF="$ZARF" scripts/part-a.sh ) 2>&1 | strip | grep -E "^===|^exit=|tarball:|status=|ERR|WRN" | head -80
cat "$ROOT/work/partA-results.md" 2>/dev/null | head -20

echo; echo "### Part 2: default init package, verified as the docs say"
step "download-init help" "$ZARF" tools download-init --help
step "download init package" "$ZARF" tools download-init
INIT=$(ls "$W"/zarf-init-*.tar.zst 2>/dev/null | head -n1); echo "init file: ${INIT:-none}"
if [ -n "${INIT:-}" ]; then
  step "inspect definition (apiVersion, build)" bash -c "zstd -d -c '$INIT' | tar -xOf - zarf.yaml | head -20"
  step "verify with the identity from the docs (release.yml)" "$ZARF" package verify "$INIT" --certificate-identity-regexp "$RE_DOCS" --certificate-oidc-issuer "$ISSUER"
  step "verify with publish-v1beta1-init-package.yml identity" "$ZARF" package verify "$INIT" --certificate-identity-regexp "$RE_V1B" --certificate-oidc-issuer "$ISSUER"
fi

echo; echo "### Part 3: the v1.0.1 package from our earlier release, checked by this newer Zarf"
step "pull" "$ZARF" package pull oci://ghcr.io/jay2006sawant/packages/release-proof:0.1.0
P=$(ls "$W"/zarf-package-release-proof-*.tar.zst 2>/dev/null | head -n1)
[ -n "${P:-}" ] && step "verify (pinned identity)" "$ZARF" package verify "$P" --certificate-identity-regexp '^https://github.com/Jay2006sawant/zarf-release-proof/\.github/workflows/release\.yml@refs/tags/.*$' --certificate-oidc-issuer "$ISSUER"
