#!/usr/bin/env bash
# Tests: (1) attachments inside a package, (2) an image pinned by digest, (3) a wrong digest, (4) an arm64 build from an amd64 runner.
# Usage: ZARF=$(which zarf) scripts/evidence-test.sh   (needs zstd, tar, jq, python3)
set -uo pipefail
: "${ZARF:?}"
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
step() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 600 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip | tail -${TAILN:-30}; echo "exit=$c"; return 0; }
ROOT=$(pwd); W="$ROOT/work-ev"; rm -rf "$W"; mkdir -p "$W"; cd "$W"
export COSIGN_PASSWORD=throwaway-test-password
"$ZARF" version

echo "##### resolve the image digest"
step "registry digest for httpd:alpine3.18" "$ZARF" tools registry digest docker.io/library/httpd:alpine3.18
DIGEST=$("$ZARF" tools registry digest docker.io/library/httpd:alpine3.18 2>/dev/null | tail -n1 | tr -d '[:space:]'); echo "digest=$DIGEST"

mkp() { # dir imagename
  rm -rf "$1"; cp -r "$ROOT/pkg-evidence" "$1"
  jq -n --arg repo "${GITHUB_REPOSITORY:-local}" --arg sha "${GITHUB_SHA:-local}" --arg run "${GITHUB_RUN_ID:-local}" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg img "$2" \
    '{repository:$repo, commit:$sha, run:$run, created_at:$at, image:$img, note:"test evidence file"}' > "$1/evidence.json"
  cat > "$1/zarf.yaml" <<EOF
apiVersion: zarf.dev/v1beta1
kind: ZarfPackageConfig
metadata:
  name: release-proof-evidence
  version: 0.1.0
components:
  - name: httpd-local
    manifests:
      - name: simple-httpd-deployment
        namespace: httpd
        files:
          - httpd-deployment.yaml
    images:
      - name: $2
attachments:
  readme: PACKAGE-README.md
  evidence: evidence.json
EOF
}

echo; echo "##### 1+2. attachments and a digest-pinned image (amd64)"
mkp pkg-a "httpd:alpine3.18@$DIGEST"
step "create" "$ZARF" package create pkg-a --confirm --output out-a
TAR=$(ls out-a/*.tar.zst | head -n1); echo "tarball=$TAR"
echo "--- archive listing (top 40)"; zstd -d -c "$TAR" | tar -tf - | head -40
step "inspect attachments --help" "$ZARF" package inspect attachments --help
step "inspect attachments" "$ZARF" package inspect attachments "$TAR"
step "inspect images" "$ZARF" package inspect images "$TAR"
echo "--- images/index.json"; mkdir x && zstd -d -c "$TAR" | tar -xf - -C x && jq -c '.manifests[] | {digest, mediaType, annotations, platform}' x/images/index.json 2>&1 | head -10

echo; echo "##### signing the package and tampering with an attachment"
step "generate key" timeout 90 python3 "$ROOT/scripts/genkey.py" "$ZARF" "$COSIGN_PASSWORD"
step "sign" "$ZARF" package sign "$TAR" --signing-key ./cosign.key --output ./signed --confirm
SIGNED=./signed/$(basename "$TAR")
step "verify signed" "$ZARF" package verify "$SIGNED" --key ./cosign.pub
rm -rf t && mkdir t && zstd -d -c "$SIGNED" | tar -xf - -C t
AT=$(cd t && find . -name evidence.json | head -n1); echo "attachment inside archive: $AT"
[ -n "$AT" ] && (cd t && echo '{"tampered":true}' > "$AT" && tar -cf - . | zstd -q -o "../tampered-evidence.tar.zst")
step "verify package with TAMPERED evidence.json (expect fail)" "$ZARF" package verify ./tampered-evidence.tar.zst --key ./cosign.pub

echo; echo "##### 3. wrong digest"
mkp pkg-w "httpd:alpine3.18@sha256:0000000000000000000000000000000000000000000000000000000000000000"
step "create with a wrong digest (expect fail)" "$ZARF" package create pkg-w --confirm --output out-w

echo; echo "##### 4. arm64 package built on an amd64 runner"
step "create arm64" "$ZARF" package create pkg-a --confirm -a arm64 --output out-arm
ls -l out-arm 2>/dev/null
ARM=$(ls out-arm/*.tar.zst 2>/dev/null | head -n1)
if [ -n "${ARM:-}" ]; then mkdir y && zstd -d -c "$ARM" | tar -xf - -C y && jq -c '.manifests[] | {digest, annotations, platform}' y/images/index.json 2>&1 | head -10; step "inspect images (arm64)" "$ZARF" package inspect images "$ARM"; fi

echo; echo "##### 5. pin a single platform: the per-platform manifest digest instead of the index digest"
# Finding from run 48770085317: pinning the index (manifest list) digest packaged all 7 platforms (124 MB, 7 SBOMs).
AMD=$(jq -r '.manifests[] | select(.platform.architecture=="amd64") | .digest' x/images/index.json | head -n1)
ARM64=$(jq -r '.manifests[] | select(.platform.architecture=="arm64") | .digest' x/images/index.json | head -n1)
echo "amd64 manifest digest: $AMD"; echo "arm64 manifest digest: $ARM64"
ls -l out-a/*.tar.zst
mkp pkg-p "httpd:alpine3.18@$AMD"
step "create with the amd64 manifest digest" "$ZARF" package create pkg-p --confirm --output out-p
ls -l out-p/*.tar.zst; PTAR=$(ls out-p/*.tar.zst | head -n1)
step "inspect images (amd64 manifest digest)" "$ZARF" package inspect images "$PTAR"
rm -rf z && mkdir z && zstd -d -c "$PTAR" | tar -xf - -C z && jq -c '.manifests[] | {digest, platform}' z/images/index.json | head
mkp pkg-q "httpd:alpine3.18@$ARM64"
step "create amd64-labelled package with the arm64 manifest digest" "$ZARF" package create pkg-q --confirm --output out-q
ls -l out-q/*.tar.zst 2>/dev/null
