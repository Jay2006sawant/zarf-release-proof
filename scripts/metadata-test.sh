#!/usr/bin/env bash
# Tests real supply-chain metadata carried as package attachments:
#   a vulnerability scan result (Trivy JSON) and a VEX statement (OpenVEX).
# Questions: does Zarf carry them intact, does the signature cover them, does Zarf
# interpret them, and can a consumer read them back?
# Usage: ZARF=$(which zarf) scripts/metadata-test.sh   (needs docker, zstd, tar, jq, python3)
set -uo pipefail
: "${ZARF:?}"
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
step() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 600 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip | tail -${TAILN:-20}; echo "exit=$c"; return 0; }
ROOT=$(pwd); W="$ROOT/work-meta"; rm -rf "$W"; mkdir -p "$W"; cd "$W"
export COSIGN_PASSWORD=throwaway-test-password
IMAGE=docker.io/library/httpd:alpine3.18
"$ZARF" version

echo "##### 1. make the metadata"
docker run --rm -u "$(id -u):$(id -g)" -e TRIVY_CACHE_DIR=/tmp/trivy -v "$W":/out ghcr.io/aquasecurity/trivy:latest --version
docker run --rm -u "$(id -u):$(id -g)" -e TRIVY_CACHE_DIR=/tmp/trivy -v "$W":/out ghcr.io/aquasecurity/trivy:latest \
  image --quiet --format json --severity HIGH,CRITICAL --output /out/scan.json "$IMAGE"
[ -s scan.json ] || { echo "no scan.json produced"; exit 1; }
COUNT=$(jq '[.Results[]?.Vulnerabilities[]?] | length' scan.json); echo "HIGH/CRITICAL findings in the scan: $COUNT"
CVE=$(jq -r '[.Results[]?.Vulnerabilities[]?.VulnerabilityID][0] // empty' scan.json)
if [ -z "$CVE" ]; then echo "the scan found no HIGH/CRITICAL CVE, so there is nothing to write a VEX statement about"; exit 1; fi
echo "first CVE in the scan: $CVE"
# A VEX statement must say something true. I have not analysed this CVE, so the status is under_investigation.
jq -n --arg cve "$CVE" --arg who "${GITHUB_REPOSITORY_OWNER:-local}" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg img "$IMAGE" \
  '{"@context":"https://openvex.dev/ns/v0.2.0","@id":("https://github.com/"+$who+"/vex/test"),"author":$who,"timestamp":$at,"version":1,
    "statements":[{"vulnerability":{"name":$cve},"products":[{"@id":("pkg:oci/httpd?repository_url=docker.io/library/httpd&tag=alpine3.18")}],"status":"under_investigation"}]}' > openvex.json
jq -c . openvex.json

mkp() { # dir scanfile vexfile
  rm -rf "$1"; mkdir "$1"; cp "$ROOT/pkg-evidence/httpd-deployment.yaml" "$ROOT/pkg-evidence/PACKAGE-README.md" "$1/"
  cp "$2" "$1/scan.json"; cp "$3" "$1/openvex.json"
  cat > "$1/zarf.yaml" <<EOT
apiVersion: zarf.dev/v1beta1
kind: ZarfPackageConfig
metadata:
  name: release-proof-metadata
  version: 0.1.0
components:
  - name: httpd-local
    manifests:
      - name: simple-httpd-deployment
        namespace: httpd
        files:
          - httpd-deployment.yaml
    images:
      - name: httpd:alpine3.18
attachments:
  readme: PACKAGE-README.md
  scan: scan.json
  vex: openvex.json
EOT
}

echo; echo "##### 2. create, sign, verify"
mkp pkg-ok scan.json openvex.json
step "create" "$ZARF" package create pkg-ok --confirm --output out-ok
TAR=$(ls out-ok/*.tar.zst | head -n1); echo "tarball=$TAR"
step "generate key" timeout 90 python3 "$ROOT/scripts/genkey.py" "$ZARF" "$COSIGN_PASSWORD"
step "sign" "$ZARF" package sign "$TAR" --signing-key ./cosign.key --output ./signed --confirm
SIGNED=./signed/$(basename "$TAR")
step "verify signed package (expect pass)" "$ZARF" package verify "$SIGNED" --key ./cosign.pub

echo; echo "##### 3. can a consumer read the metadata back, unchanged?"
rm -rf got && mkdir got && (cd got && "$ZARF" package inspect attachments "../$SIGNED" 2>&1 </dev/null | strip | tail -5)
FOUND_SCAN=$(find got -name scan.json | head -n1); FOUND_VEX=$(find got -name openvex.json | head -n1)
echo "extracted scan: ${FOUND_SCAN:-none}   extracted vex: ${FOUND_VEX:-none}"
[ -n "$FOUND_SCAN" ] && { cmp scan.json "$FOUND_SCAN" && echo "scan.json: identical to the original"; }
[ -n "$FOUND_VEX" ] && { cmp openvex.json "$FOUND_VEX" && echo "openvex.json: identical to the original"; }
if [ -n "$FOUND_SCAN" ] && [ -n "$FOUND_VEX" ]; then
  echo "--- what a consumer can read with jq, no Zarf needed"
  echo "findings: $(jq '[.Results[]?.Vulnerabilities[]?] | length' "$FOUND_SCAN")"
  echo "vex: $(jq -c '.statements[] | {cve: .vulnerability.name, status}' "$FOUND_VEX")"
fi

echo; echo "##### 4. does the signature cover the metadata?"
tamper() { # name content outfile
  rm -rf t && mkdir t && zstd -d -c "$SIGNED" | tar -xf - -C t
  local f; f=$(cd t && find . -name "$1" | head -n1); echo "inside archive: $f"
  [ -n "$f" ] || return 1
  printf '%s' "$2" > "t/$f"; (cd t && tar -cf - . | zstd -q -o "$3")
}
tamper scan.json '{"Results":[]}' ../tampered-scan.tar.zst
step "verify with scan.json replaced by an empty result (expect fail)" "$ZARF" package verify ./tampered-scan.tar.zst --key ./cosign.pub
tamper openvex.json "$(jq '.statements[0].status="not_affected"' openvex.json)" ../tampered-vex.tar.zst
step "verify with the VEX status changed to not_affected (expect fail)" "$ZARF" package verify ./tampered-vex.tar.zst --key ./cosign.pub

echo; echo "##### 5. does Zarf interpret the metadata?"
echo 'this is not json at all' > bad-scan.json; echo 'neither is this' > bad-vex.json
mkp pkg-bad bad-scan.json bad-vex.json
step "create with attachments that are not valid JSON (does Zarf care?)" "$ZARF" package create pkg-bad --confirm --output out-bad
ls -l out-bad 2>/dev/null
echo "--- vex that claims not_affected for a CVE the scan found, signed and verified: would Zarf notice?"
jq '.statements[0].status="not_affected"' openvex.json > vex-contradict.json
mkp pkg-contra scan.json vex-contradict.json
step "create with a VEX that contradicts the scan" "$ZARF" package create pkg-contra --confirm --output out-contra
ls -l out-contra 2>/dev/null
