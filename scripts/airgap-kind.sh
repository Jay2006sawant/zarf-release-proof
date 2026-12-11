#!/usr/bin/env bash
# Air-gap test on a GitHub runner. Phase 1 (online): fetch the init package and our package, create a kind cluster.
# Phase 2: cut the network (a) for the Zarf user with iptables owner match and (b) for the kind network's traffic to the outside.
# Phase 3 (no network): verify, init and deploy from local files with --verify=always.
# Usage: ZARF=$(which zarf) scripts/airgap-kind.sh   (needs docker, kind, kubectl, sudo, python3, zstd)
set -uo pipefail
: "${ZARF:?}"
ISSUER=https://token.actions.githubusercontent.com
RE_INIT='^https://github.com/zarf-dev/zarf/\.github/workflows/publish-v1beta1-init-package\.yml@.*$'
RE_PKG='^https://github.com/Jay2006sawant/zarf-release-proof/\.github/workflows/release\.yml@refs/tags/.*$'
strip() { sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
step() { local t="$1"; shift; echo "=== $t"; local o c; o=$(timeout 900 "$@" 2>&1 </dev/null); c=$?; echo "$o" | strip | tail -${TAILN:-25}; echo "exit=$c"; return 0; }
ROOT=$(pwd); W="$ROOT/work-air"; rm -rf "$W"; mkdir -p "$W/kit"; cd "$W/kit"

echo "##### PHASE 1: online preparation"
"$ZARF" version
step "download init package" "$ZARF" tools download-init
step "pull our package" "$ZARF" package pull oci://ghcr.io/jay2006sawant/packages/release-proof:0.1.0
INIT=$(ls zarf-init-*.tar.zst | head -n1); PKG=$(ls zarf-package-release-proof-*.tar.zst | head -n1); echo "init=$INIT pkg=$PKG"
mkdir bad && zstd -d -c "$PKG" | tar -xf - -C bad && (cd bad && sed -i '0,/release-proof/s//release-proof-x/' zarf.yaml && tar -cf - . | zstd -q -o "../tampered-$PKG") && rm -rf bad
step "create kind cluster" kind create cluster --name airgap --kubeconfig "$W/kubeconfig"
cp "$ZARF" "$W/kit/zarf"

echo; echo "##### PHASE 2: cut the network"
sudo useradd -m airgap 2>&1 | head -2
sudo mkdir -p /home/airgap/kit && sudo cp -r "$W/kit/." /home/airgap/kit/ && sudo cp "$W/kubeconfig" /home/airgap/kubeconfig && sudo chown -R airgap:airgap /home/airgap
SUBNET=$(docker network inspect kind -f '{{range .IPAM.Config}}{{.Subnet}} {{end}}' | tr ' ' '\n' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/' | head -n1); echo "kind subnet: $SUBNET"
sudo iptables -I OUTPUT 1 -m owner --uid-owner airgap ! -o lo -j DROP
sudo iptables -I DOCKER-USER 1 -s "$SUBNET" ! -d "$SUBNET" -j DROP
sudo iptables -S OUTPUT | head -3; sudo iptables -S DOCKER-USER | head -3
# Finding from run 48768033955: `timeout` cannot run a shell function (exit 127), so as_air is a real script.
cat > "$W/as_air" <<'EOS'
#!/usr/bin/env bash
# Finding from run 48768360543: with the runner environment passed through, Zarf looked for /home/runner/.config/helm/registry/config.json, could not read it and panicked at startup (nil pointer in newHelmCommand), even for `zarf package verify`. Start from an empty environment.
exec sudo -u airgap env -i HOME=/home/airgap PATH=/usr/local/bin:/usr/bin:/bin KUBECONFIG=/home/airgap/kubeconfig bash -c "cd /home/airgap/kit && $1"
EOS
chmod +x "$W/as_air"; as_air() { "$W/as_air" "$1"; }
step "PROOF: zarf user cannot reach ghcr.io" "$W/as_air" "curl -sS -m 8 -o /dev/null -w '%{http_code}' https://ghcr.io"
step "PROOF: zarf user cannot reach 1.1.1.1" "$W/as_air" "curl -sS -m 8 -o /dev/null -w '%{http_code}' https://1.1.1.1"
step "PROOF: kind node cannot reach the internet" docker exec airgap-control-plane bash -c "timeout 6 bash -c '</dev/tcp/1.1.1.1/443' && echo REACHED || echo BLOCKED"
step "PROOF: zarf user still reaches the cluster API" "$W/as_air" "./zarf tools kubectl get nodes"

echo; echo "##### PHASE 3: no network, local files only"
step "verify init package (identity pinned, embedded trust root)" "$W/as_air" "./zarf package verify ./$INIT --certificate-identity-regexp '$RE_INIT' --certificate-oidc-issuer $ISSUER"
TAILN=40 step "zarf init from local file, --verify=always" "$W/as_air" "./zarf init ./$INIT --verify=always --certificate-identity-regexp '$RE_INIT' --certificate-oidc-issuer $ISSUER --confirm"
step "deploy TAMPERED package (expect refusal)" "$W/as_air" "./zarf package deploy ./tampered-$PKG --verify=always --certificate-identity-regexp '$RE_PKG' --certificate-oidc-issuer $ISSUER --confirm"
step "namespace httpd must not exist" kubectl --kubeconfig "$W/kubeconfig" get ns httpd
step "deploy GOOD package, --verify=always" "$W/as_air" "./zarf package deploy ./$PKG --verify=always --certificate-identity-regexp '$RE_PKG' --certificate-oidc-issuer $ISSUER --confirm"
step "wait for pods" kubectl --kubeconfig "$W/kubeconfig" -n httpd wait --for=condition=Ready pod --all --timeout=180s
step "pods" kubectl --kubeconfig "$W/kubeconfig" -n httpd get pods -o wide
step "zarf package list" "$W/as_air" "./zarf package list"
