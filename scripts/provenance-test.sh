#!/usr/bin/env bash
# Verify GitHub build provenance for a Zarf package and see whether Zarf itself uses it.
set -uo pipefail
PKG=${1:?package tarball}
REPO=${2:?owner/repo}
echo "##### 1. gh attestation verify (correct repo)"
gh attestation verify "$PKG" --repo "$REPO"; echo "exit=$?"
echo "##### 2. wrong repo"
gh attestation verify "$PKG" --repo zarf-dev/zarf; echo "exit=$?"
echo "##### 3. tampered copy"
cp "$PKG" tampered.tar.zst; printf 'x' >> tampered.tar.zst
gh attestation verify tampered.tar.zst --repo "$REPO"; echo "exit=$?"
echo "##### 4. does zarf mention attestations or provenance?"
zarf package verify --help 2>&1 | grep -iE "attest|provenance|slsa|in-toto" || echo "no match in package verify help"
zarf package inspect --help 2>&1 | grep -iE "attest|provenance|slsa|in-toto" || echo "no match in package inspect help"
echo "##### 5. zarf package verify on the attested, unsigned package"
zarf package verify "$PKG"; echo "exit=$?"
