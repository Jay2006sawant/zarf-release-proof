#!/usr/bin/env bash
# Deploy the verified package to a kind cluster, and show that a tampered package is refused before anything is deployed.
# Usage: ZARF=$(which zarf) OWNER=jay2006sawant REPO_ID=Jay2006sawant/zarf-release-proof TAG=0.1.0 scripts/deploy-kind.sh
set -uo pipefail
: "${ZARF:?}"; : "${OWNER:?}"; : "${REPO_ID:?}"; : "${TAG:?}"
ISSUER=https://token.actions.githubusercontent.com
IDRE="^https://github.com/${REPO_ID}/\\.github/workflows/release\\.yml@refs/tags/.*\$"
ROOT=$(pwd); W="$ROOT/work-k"; rm -rf "$W"; mkdir -p "$W"; cd "$W"
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
step() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 600 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip | tail -40; echo "exit=$c"; return 0; }

echo "--- tools"; which kind kubectl docker || true; kind version 2>&1 | head -1; kubectl version --client 2>&1 | head -1
step "create kind cluster" kind create cluster --name proof
step "cluster nodes" kubectl get nodes
# Finding from run 48634216498: `zarf init --confirm` alone fails ("requires a zarf-init package... not found"). Fetch it from OCI and verify Zarf'"'"'s own keyless signature (identity from package-signing.mdx).
INITRE='^https://github.com/zarf-dev/zarf/\.github/workflows/release\.yml@refs/tags/.*$'
step "zarf init from oci, verified with zarf-dev's release identity" "$ZARF" init oci://ghcr.io/zarf-dev/packages/init:v1.0.1 --verify=always --certificate-identity-regexp "$INITRE" --certificate-oidc-issuer "$ISSUER" --confirm
step "pull package from ghcr" "$ZARF" package pull "oci://ghcr.io/${OWNER}/packages/release-proof:${TAG}"
PKG=$(ls "$W"/zarf-package-*.tar.zst | head -n1); NAME=$(basename "$PKG")

# Finding from run 48634216498: `--verify always` (with a space) is parsed as an extra argument; the flag takes an optional value, so use --verify=always.
# Tamper: change zarf.yaml and try to deploy with --verify=always. Must be refused, and nothing may appear in the cluster.
mkdir bad && zstd -d -c "$PKG" | tar -xf - -C bad && (cd bad && sed -i '0,/release-proof/s//release-proof-x/' zarf.yaml && tar -cf - . | zstd -q -o "$W/tampered-$NAME")
step "deploy TAMPERED package with --verify=always (expect refusal)" "$ZARF" package deploy "$W/tampered-$NAME" --verify=always --certificate-identity-regexp "$IDRE" --certificate-oidc-issuer "$ISSUER" --confirm
step "namespace httpd must not exist yet" kubectl get ns httpd

step "deploy GOOD package with --verify=always" "$ZARF" package deploy "$PKG" --verify=always --certificate-identity-regexp "$IDRE" --certificate-oidc-issuer "$ISSUER" --confirm
step "wait for pods" kubectl -n httpd wait --for=condition=Ready pod --all --timeout=180s
step "pods" kubectl -n httpd get pods -o wide
step "zarf package list" "$ZARF" package list
