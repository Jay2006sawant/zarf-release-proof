# Kind deployment and incremental workflow
## Kind deployment (run 48634514980, `logs/deploy-kind/48634514980/deploy-kind.log`; first attempt 48634216498 kept)
Cluster: kind v0.33.0, node image v1.37.0, preinstalled on the runner. Zarf v1.0.1.

| Step | Exit | What happened |
|---|---|---|
| `zarf init --confirm` (run 1) | 1 | `this command requires a zarf-init package, but one was not found on the local system` |
| `zarf package deploy ... --verify always` (run 1) | 1 | `accepts at most 1 arg(s), received 2`: the flag takes an optional value, so it must be written `--verify=always` |
| `zarf init oci://ghcr.io/zarf-dev/packages/init:v1.0.1 --verify=always` with the Zarf release identity | 0 | init complete (the log tail I kept does not show the verification lines) |
| deploy tampered package, `--verify=always` | 1 | `unable to load package: signature verification failed ... invalid signature`; namespace `httpd` did not exist afterwards |
| deploy good package, `--verify=always` | 0 | `Verified OK`; two `httpd-deployment` pods Ready |
| `zarf package list` | 0 | init and release-proof both listed, connectivity `airgap` |

Observation: the init package from that OCI tag logged `v1alpha1 packages are deprecated`, while the v1.0 docs say the default init package moved to v1beta1. I have not checked why.
Not tested: deploying with the network cut off from the cluster side.

## Incremental workflow (run 48635440129, `logs/incremental/48635440129/`)
`incremental-legacy.yml` = plain build, checksums, pre-release. `incremental-with-evidence.yml` = the same plus `zarf-evidence`, `zarf-verify` (read-only, pinned identity) and `zarf-publish`.
All five jobs passed; the evidence package `release-lab-binary` was signed with identity `.../incremental-with-evidence.yml@refs/heads/main`, verified, and published to `ghcr.io/jay2006sawant/packages/release-lab-binary`.
The existing release job was left untouched (only the release name differs). The added jobs use `continue-on-error: true`.
Limits: the evidence job wraps only the one binary; it does not attach evidence to the GitHub release itself; I did not test a failure of the evidence jobs.
