#!/usr/bin/env bash
# Build Zarf from source at a release tag, then use that binary to initialise a kind cluster
# and deploy a third-party app (podinfo) from a signed package.
# Usage: scripts/from-source.sh   (needs go, make, git, docker, kind, kubectl, python3)
set -uo pipefail
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
step() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 900 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip | tail -${TAILN:-25}; echo "exit=$c"; return 0; }
TAG=${ZARF_TAG:-v1.1.0}
ISSUER=https://token.actions.githubusercontent.com
RE_INIT='^https://github.com/zarf-dev/zarf/\.github/workflows/publish-v1beta1-init-package\.yml@.*$'
ROOT=$(pwd); W="$ROOT/work-src"; rm -rf "$W"; mkdir -p "$W"; cd "$W"
export COSIGN_PASSWORD=throwaway-test-password

echo "##### 1. build Zarf $TAG from source"
git clone --quiet --depth 1 --branch "$TAG" https://github.com/zarf-dev/zarf zarf-src || { echo "clone failed"; exit 1; }
cd zarf-src
echo "commit: $(git rev-parse HEAD)"; grep -m2 -E '^(module|go) ' go.mod; go version
TAILN=15 step "make build-cli-linux-amd" make build-cli-linux-amd
ls -l build/ 2>&1 | head
ZARF=$(ls "$PWD"/build/zarf* 2>/dev/null | grep -v -E 'init|package|\.tar|\.sha|\.zst' | head -n1)
[ -x "$ZARF" ] || { echo "no built binary found"; exit 1; }
echo "binary: $ZARF"
step "zarf version (built from source)" "$ZARF" version
echo "--- where the signing code lives"
grep -rln "zarf.bundle.sig" --include=*.go src | head -8
cd "$W"

echo; echo "##### 2. cluster and init, using the source-built binary"
step "create kind cluster" kind create cluster --name src
step "download the init package" "$ZARF" tools download-init
INIT=$(ls zarf-init-*.tar.zst | head -n1); echo "init=$INIT"
TAILN=30 step "zarf init, --verify=always, pinned identity" "$ZARF" init "./$INIT" --verify=always --certificate-identity-regexp "$RE_INIT" --certificate-oidc-issuer "$ISSUER" --confirm

echo; echo "##### 3. package, sign and deploy a third-party app"
step "create podinfo package" "$ZARF" package create "$ROOT/pkg-podinfo" --confirm --output out
TAR=$(ls out/*.tar.zst | head -n1); echo "tarball=$TAR"; ls -l "$TAR"
for try in 1 2 3; do
  rm -f cosign.key cosign.pub
  step "generate key, attempt $try" timeout 90 python3 "$ROOT/scripts/genkey.py" "$ZARF" "$COSIGN_PASSWORD"
  [ -f cosign.key ] && break
done
[ -f cosign.key ] || { echo "FATAL: no key generated"; exit 1; }
step "sign" "$ZARF" package sign "$TAR" --signing-key ./cosign.key --output ./signed --confirm
SIGNED=./signed/$(basename "$TAR")
step "verify signed package" "$ZARF" package verify "$SIGNED" --key ./cosign.pub
echo "--- deploy flags for verification"; "$ZARF" package deploy --help 2>&1 | grep -iE -- "--key|--verify|--certificate" | head
TAILN=30 step "deploy with --verify=always" "$ZARF" package deploy "$SIGNED" --key ./cosign.pub --verify=always --confirm
step "rollout" kubectl -n podinfo rollout status deploy/podinfo --timeout=180s
step "pods" kubectl -n podinfo get pods -o wide
echo "--- ask the app itself"
kubectl -n podinfo port-forward svc/podinfo 9898:9898 >/dev/null 2>&1 & PF=$!
sleep 5
curl -s -m 10 localhost:9898 | head -c 600; echo
kill $PF 2>/dev/null
step "zarf package list" "$ZARF" package list
