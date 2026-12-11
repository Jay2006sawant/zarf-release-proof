# Air-gap deploy test (Zarf v1.1.0, kind)
Run 48768715947, `logs/airgap/48768715947/airgap.log`. Script: `scripts/airgap-kind.sh`. Two earlier runs are kept: 48768033955 (my script bug: `timeout` cannot run a shell function) and 48768360543 (Zarf panicked at startup because the runner's environment pointed it at an unreadable Helm config path; fixed by starting from an empty environment).

## How the network was cut
Phase 1 (online): download the init package (`zarf tools download-init`), pull the release package from ghcr, create the kind cluster.
Phase 2: a separate Linux user `airgap` runs Zarf. An iptables rule drops all of that user's traffic that does not go over the loopback interface, and a second rule drops traffic from the kind Docker network to anything outside it.
Phase 3: as that user, verify, `zarf init` and `zarf package deploy` from local files only.

## Proof the network was cut
| Check | Result |
|---|---|
| as the Zarf user: `curl https://ghcr.io` | timed out after 8 s, exit 28 |
| as the Zarf user: `curl https://1.1.1.1` | timed out after 8 s, exit 28 |
| from the kind node: TCP to 1.1.1.1:443 | BLOCKED |
| Zarf user to the cluster API (loopback) | `kubectl get nodes` returned the node Ready |

## Results with no network
| Step | Exit | Result |
|---|---|---|
| verify the v1beta1 init package, pinned identity `publish-v1beta1-init-package.yml`, embedded trust root | 0 | checksum and signature PASSED |
| `zarf init ./zarf-init-amd64-v1.1.0.tar.zst --verify=always` with the same identity | 0 | init complete; registry, injector and agent deployed |
| deploy a tampered copy of the release package, `--verify=always` | 1 | `invalid signature when validating ASN.1 encoded signature`; namespace `httpd` did not exist afterwards |
| deploy the good package, `--verify=always`, identity pinned to the release workflow | 0 | two `httpd-deployment` pods Ready |
| `zarf package list` | 0 | init and release-proof, connectivity `airgap` |

## Limits
- This is an approximation on a shared runner: the block applies to one Linux user and to the kind network. The runner itself, Docker and the kind node image were online earlier.
- Verification used the trust root embedded in Zarf; I did not repeat this with `--trusted-root`.
- One image (httpd by tag), amd64 only.
- Observation: when the environment pointed Zarf at an unreadable Helm config path, every command, including `package verify`, panicked at startup (nil pointer in `newHelmCommand`) instead of printing a clean error. I did not look into whether this is worth reporting.
