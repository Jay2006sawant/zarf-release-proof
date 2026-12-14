#!/usr/bin/env bash
# Registry evidence check: for some images, is the signature stored for the image INDEX also stored for the
# linux/amd64 image MANIFEST (the digest a single-platform Zarf package keeps and that actually runs)?
# Read-only: anonymous reads of public images. Writes out/registry-evidence.tsv.
# Needs: zarf, cosign, jq, curl.
set -uo pipefail
FAILED=0
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
finish() { echo; if [ $FAILED -ne 0 ]; then echo "RESULT: at least one image could not be read"; exit 1; fi; echo "RESULT: every image was read; the table above is the result"; }
VERSION="${VERSION:-v1.21.3}"
KEY_URL=https://cert-manager.io/public-keys/cert-manager-pubkey-2021-09-20.pem
rm -rf out && mkdir -p out && cd out
echo "--- tools"; zarf version; cosign version 2>&1 | grep -i gitversion
curl -sSfL -o upstream.pem "$KEY_URL" && sha256sum upstream.pem
printf 'image\tindex_digest\tamd64_digest\tis_index\tindex_sig_tag\tamd64_sig_tag\tindex_referrers_tag\tamd64_referrers_tag\tcosign_key_index\tcosign_key_amd64\n' > registry-evidence.tsv

hex() { echo "${1#sha256:}"; }
has_tag() { # has_tag repo tag -> yes/no
  if zarf tools registry digest "$1:$2" >/dev/null 2>&1 </dev/null; then echo yes; else echo no; fi
}

check() { # check <image-ref-with-tag> <yes|no: verify with the cert-manager key>
  local ref="$1" verify="$2" repo tag idx man amd is_idx
  repo="${ref%:*}"; tag="${ref##*:}"
  echo "=== $ref"
  idx=$(zarf tools registry digest "$ref" 2>/dev/null </dev/null | tail -n1)
  echo "tag digest: ${idx:-ERROR}"
  if [ -z "$idx" ]; then printf '%s\tERROR\t\t\t\t\t\t\t\t\n' "$ref" >> registry-evidence.tsv; FAILED=1; return; fi
  man=$(zarf tools registry manifest "$ref" 2>/dev/null </dev/null)
  amd=$(echo "$man" | jq -r '[.manifests[]? | select(.platform.os=="linux" and .platform.architecture=="amd64")][0].digest // empty')
  if [ -n "$amd" ]; then is_idx=yes; else is_idx=no; amd="$idx"; fi
  echo "is image index: $is_idx; linux/amd64 manifest: $amd"
  local ist ast irt art ki=- ka=-
  ist=$(has_tag "$repo" "sha256-$(hex "$idx").sig"); ast=$(has_tag "$repo" "sha256-$(hex "$amd").sig")
  irt=$(has_tag "$repo" "sha256-$(hex "$idx")");     art=$(has_tag "$repo" "sha256-$(hex "$amd")")
  echo ".sig tag: index=$ist amd64=$ast | referrers-fallback tag: index=$irt amd64=$art"
  if [ "$verify" = yes ]; then
    for which in idx amd; do
      d=$idx; [ $which = amd ] && d=$amd
      out=$(cosign verify --signature-digest-algorithm sha512 --insecure-ignore-tlog --key upstream.pem "$repo@$d" 2>&1 </dev/null); code=$?
      echo "cosign verify ($which $d) exit=$code"; echo "$out" | strip | tail -3
      r=fail; [ $code -eq 0 ] && r=pass
      [ $which = idx ] && ki=$r || ka=$r
    done
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ref" "$idx" "$amd" "$is_idx" "$ist" "$ast" "$irt" "$art" "$ki" "$ka" >> registry-evidence.tsv
}

for n in cert-manager-controller cert-manager-webhook cert-manager-cainjector cert-manager-acmesolver cert-manager-startupapicheck; do
  check "quay.io/jetstack/$n:$VERSION" yes
done
check "ghcr.io/zarf-dev/zarf/agent:v1.1.0" no
check "ghcr.io/stefanprodan/podinfo:6.4.0" no
echo; echo "=== table"; column -t -s$'\t' registry-evidence.tsv
finish
