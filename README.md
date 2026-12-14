# zarf-release-proof

I used [Zarf](https://github.com/zarf-dev/zarf) the way a package consumer would and tested what its signing and verification do when things go right and when they go wrong. Everything runs on GitHub Actions, and each result below links to a committed log.

Zarf versions used: v1.0.1 for the first tests, v1.1.0 for the later ones. The version for each test is in its results file.

Some runs failed while I was building the tests. The logs for the main failures are kept and explained in the results files. A few repeat runs of the same test were removed from the history. The commit history was later squashed into topic commits; each message lists the run IDs whose logs it adds. A from-source experiment (building Zarf from source and deploying podinfo) was removed together with its logs.

## What I tested

| Question | Answer in short | Details |
|---|---|---|
| What would a secure release guide say? | A draft with six practices, built only from the tests in this repo. | `docs/SECURE-RELEASE-GUIDE.md` |
| Does Zarf catch a changed or unsigned package? | Yes. A changed file, a changed `zarf.yaml` and a missing signature each fail with a different message. | `docs/RESULTS-partA.md`, `scripts/part-a.sh` |
| Can a release workflow sign keyless with a small trust surface? | Yes. Only the signing job gets the identity token. Verify and publish jobs are read-only. | `.github/workflows/release.yml`, `logs/release/` |
| Can a consumer verify with no network? | Yes, with Zarf's built-in trust root or a trust root file made with `zarf tools trusted-root create`. | `docs/RESULTS-partC.md`, `scripts/part-c.sh` |
| Does a tampered package stop before it reaches a cluster? | Yes. `zarf package deploy --verify=always` refuses it. A good package deploys. | `docs/RESULTS-kind-and-incremental.md`, `scripts/deploy-kind.sh` |
| Does the whole flow work with the network cut? | Yes, on an approximation (see limits). | `docs/RESULTS-airgap.md`, `scripts/airgap-kind.sh` |
| Does it behave the same on Zarf v1.1.0? | Yes for signing. The v1beta1 init package is signed by a different workflow than the one in Zarf's docs. | `docs/RESULTS-v1.1.0.md`, `scripts/compat.sh` |
| Is evidence carried in the package protected? | Yes. A file under `attachments:` is covered by the signature. | `docs/RESULTS-evidence.md`, `scripts/evidence-test.sh` |
| Are a scan result and a VEX statement carried and protected? | Yes. Both come back byte-identical, and editing either fails verification. Zarf does not read or validate their content. | `docs/RESULTS-metadata.md`, `scripts/metadata-test.sh` |
| What does pinning an image by digest do? | An index digest packages all 7 platforms (124 MB). A per-platform digest gives 18 MB. A digest for the wrong architecture was accepted without a warning. | `docs/RESULTS-evidence.md` |
| Does Zarf use GitHub build provenance? | No. `gh attestation verify` works on the package, but Zarf does not read it. They are two separate checks. | `docs/RESULTS-provenance.md`, `scripts/provenance-test.sh` |
| Can evidence be added to an existing pipeline without changing it? | Yes. The same pipeline is built plain and with evidence jobs added in one block; the build and release jobs are unchanged. The same pipeline is also added in three stages (sign, verify, evidence), each with its own run: `docs/RESULTS-staged.md`. | `.github/workflows/incremental-*.yml`, `.github/workflows/staged-*.yml`, `docs/RESULTS-staged.md` |
| Is the signature on an image index also on the amd64 image a package keeps? | No, for all 7 images checked (5 cert-manager, Zarf agent, podinfo). `cosign verify` passes at the index digest and finds no signature at the amd64 digest. Signed at the index, not at the platform image. | `scripts/registry-evidence.sh`, `docs/RESULTS-registry.md`, `logs/registry/` |

## Consumer guide

These commands ran in `logs/partC/48630752967`. You need the Zarf binary.

1. Pull the package:
   ```
   zarf package pull oci://ghcr.io/jay2006sawant/packages/release-proof:0.1.0
   ```
2. Verify it. Name who signed it. Without these flags Zarf will not verify a keyless package:
   ```
   zarf package verify zarf-package-release-proof-amd64-0.1.0.tar.zst \
     --certificate-identity-regexp '^https://github.com/Jay2006sawant/zarf-release-proof/\.github/workflows/release\.yml@refs/tags/.*$' \
     --certificate-oidc-issuer https://token.actions.githubusercontent.com
   ```
   Success prints `checksum verification status=PASSED` and `signature verification status=PASSED`.
3. Deploy only after verifying. Write the flag as `--verify=always`; with a space Zarf reads `always` as an extra argument.
4. Extract the SBOM with `zarf package inspect sbom <package> --output ./sbom`. This command does not verify the signature. Verify first.
5. Offline: carry the Zarf binary, the package file and the identity values. Verification worked with no network. To deploy as well as verify, also carry the Zarf init package for the same Zarf version and the identity of the workflow that signed it (`docs/RESULTS-airgap.md`).

Note: `package pull`, `package publish` and `package inspect sbom` print `package signature not verified; continuing` when you give them no verification details. They do not stop.

## What the errors mean

These messages are copied from the logs.

| Message | Cause |
|---|---|
| `expected sha256 of ... to be ..., found ...` | a file in the package was changed |
| `invalid signature when validating ASN.1 encoded signature` | `zarf.yaml` was changed after signing |
| `neither bundle nor legacy signature exists` | `zarf.bundle.sig` is missing |
| `no matching CertificateIdentity found` | signed by a different identity than the one you pinned |
| `provide --certificate-identity + --certificate-oidc-issuer` | you gave no identity flags for a keyless package |
| `unsupported TrustedRoot media type` | the trust root file is not a valid trusted root |
| `package is not signed` | you gave a key for a package that has no signature |

## Layout

| Path | Contents |
|---|---|
| `pkg/`, `pkg-evidence/` | demo Zarf packages |
| `app/` | small Go service used as the thing being released (has tests) |
| `scripts/` | the test scripts the workflows run |
| `.github/workflows/` | one workflow per test, actions pinned to full commit hashes |
| `docs/` | one results file per test |
| `logs/` | logs committed by the workflows after each run |
| `examples/incremental/` | the plain pipeline example and the package template |
| `examples/incremental-staged/` | package templates for the three-stage example (`staged-1-sign`, `staged-2-verify`, `staged-3-evidence`) |
| `FACT-SHEET.md` | run IDs and a short fact list |

## Related repository

- [zarf-cert-manager-release](https://github.com/Jay2006sawant/zarf-cert-manager-release): packages cert-manager v1.21.3 (its chart and 5 images) with Zarf. CI checks upstream's own signatures first, signs the package keylessly, then a kind job and an air-gap job deploy it with `--verify=always`.

## Limits

- The air-gap test blocks one Linux user and the kind network on a shared GitHub runner. It is not a separate machine.
- Digest and attachment results come from one image on one runner. I do not claim they hold for every package.
- I did not test multi-component packages beyond the small demos here, or custom registries other than ghcr.
- Zarf's own behaviour may change in later releases. Check the version in each results file.
- I have not opened issues or pull requests on Zarf. `docs/UPSTREAM-CANDIDATES.md` is a list of ideas only.
