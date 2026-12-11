# zarf-release-proof

Hands-on test of Zarf package signing and verification, run in public with GitHub Actions. Zarf v1.0.1.
Every claim here comes from a committed log. Failed runs are kept.

## What is here
| Item | Where |
|---|---|
| Key-based signing and tamper tests | `scripts/part-a.sh`, workflow `part-a-key-signing`, `docs/RESULTS-partA.md` |
| Keyless release on tag push (build-sign, verify, publish) | `.github/workflows/release.yml`, `logs/release/` |
| Offline verification and failure cases | `scripts/part-c.sh`, workflow `offline-verification`, `docs/RESULTS-partC.md` |
| Upstream candidates (none opened) | `docs/UPSTREAM-CANDIDATES.md` |
| Deploy to kind with verification | `scripts/deploy-kind.sh`, `docs/RESULTS-kind-and-incremental.md` |
| Air-gap deploy with the network cut | `scripts/airgap-kind.sh`, `docs/RESULTS-airgap.md` |
| Evidence as `attachments:`, digest pinning | `scripts/evidence-test.sh`, `docs/RESULTS-evidence.md` |
| Build provenance next to Zarf signing | `scripts/provenance-test.sh`, `docs/RESULTS-provenance.md` |
| Zarf v1.1.0 re-run and init package check | `scripts/compat.sh`, `docs/RESULTS-v1.1.0.md` |
| Plain pipeline vs. pipeline with evidence added | `.github/workflows/incremental-*.yml`, `examples/incremental/` |

## Consumer guide (commands that ran in `logs/partC/48630752967`)
Needs the Zarf binary (v1.0.1 used).

1. Pull the package:
   `zarf package pull oci://ghcr.io/jay2006sawant/packages/release-proof:0.1.0`
2. Verify it, pinning who signed it. Without these flags Zarf will not verify a keyless package:
   ```
   zarf package verify zarf-package-release-proof-amd64-0.1.0.tar.zst \
     --certificate-identity-regexp '^https://github.com/Jay2006sawant/zarf-release-proof/\.github/workflows/release\.yml@refs/tags/.*$' \
     --certificate-oidc-issuer https://token.actions.githubusercontent.com
   ```
   Success prints `checksum verification status=PASSED` and `signature verification status=PASSED`.
3. Extract the SBOM: `zarf package inspect sbom <package> --output ./sbom` (file: `sbom/release-proof/images/httpd_alpine3.18.json`). This command does not verify the signature; verify first.
4. Offline: carry the Zarf binary, the tarball and the identity values. Verification worked with no network both with the embedded trust root and with `--trusted-root trusted_root.json` made by `zarf tools trusted-root create --with-default-services`.

## What the errors mean (verbatim from the logs)
| Message | Cause |
|---|---|
| `expected sha256 of ... to be ..., found ...` | a file in the package was changed |
| `invalid signature when validating ASN.1 encoded signature` | `zarf.yaml` was changed after signing |
| `neither bundle nor legacy signature exists` | `zarf.bundle.sig` is missing |
| `no matching CertificateIdentity found` | signed by a different identity than you pinned |
| `provide --certificate-identity + --certificate-oidc-issuer` | you gave no identity flags for a keyless package |
| `unsupported TrustedRoot media type` | the trust root file is not a valid trusted root |

## Limits
Not tested: multi-arch, image digests. The air-gap test blocks one user and the kind network on a shared runner, not a separate machine. The test package uses a tag (`httpd:alpine3.18`), not a digest.
