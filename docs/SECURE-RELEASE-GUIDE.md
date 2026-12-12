# Secure release guide for Zarf packages (draft)

Status: a draft written from the tests in this repo, not a finished guide. Each practice below says what to do, why, how a consumer checks it, and which test or log supports it. Anything I did not test is in the last section.

Tested with Zarf v1.0.1 and v1.1.0 on GitHub Actions and ghcr.

## The six practices

| # | Practice | Evidence |
|---|---|---|
| 1 | Sign in CI, keyless, and publish the signer identity | `release.yml`, `logs/release/`, `docs/RESULTS-partC.md` |
| 2 | Consumers verify before deploying, with `--verify=always` | `logs/deploy-kind/`, `docs/RESULTS-kind-and-incremental.md` |
| 3 | Carry extra evidence inside the signed package | `logs/evidence-test/`, `docs/RESULTS-evidence.md` |
| 4 | Know which digest you pin | `logs/evidence-test/`, `docs/RESULTS-evidence.md` |
| 5 | Check build provenance as a separate step | `logs/provenance/`, `docs/RESULTS-provenance.md` |
| 6 | Give offline consumers everything they need | `logs/partC/`, `logs/airgap/`, `docs/RESULTS-airgap.md` |

## What a project publishes, and what a consumer runs

**Publish, per version:**

| Publish | Why | Evidence |
|---|---|---|
| A versioned Zarf package in an OCI registry (one tag per release) | A consumer can pull it by tag with no login | `logs/partC/`, `docs/RESULTS-partC.md` |
| The signer identity and issuer, in the release notes | Zarf will not verify a keyless package without them | `docs/RESULTS-partC.md` |
| The SBOM, inside the package | Zarf generates it at create time and it travels with the package | `docs/RESULTS-partA.md` |
| Extra evidence as `attachments:` (v1beta1) | The file is covered by the signature (practice 3) | `docs/RESULTS-evidence.md` |

**Consumer, per version:**

1. Pull: `zarf package pull oci://<registry>/<path>:<tag>`
2. Verify, naming who signed it: `zarf package verify <package> --certificate-identity-regexp '<identity>' --certificate-oidc-issuer https://token.actions.githubusercontent.com`
3. Deploy: `zarf package deploy <package> --verify=always`

I tested tag-based versions on ghcr. I did not test tag immutability, or what happens when a tag is re-pushed.

## 1. Sign in CI, keyless, and publish the signer identity

**Do:** sign in one job that is the only job with `id-token: write`. Verify and publish in separate read-only jobs. Put the signer identity and the OIDC issuer in the release notes. Pin actions to full commit hashes.

**Why:** keyless signing needs no stored secret. I generated a key in CI as well, but `zarf tools gen-key` asked for the password on a terminal and ignored `COSIGN_PASSWORD`, so that path needed a terminal driver (`scripts/genkey.py`). Zarf also refuses to verify a keyless package unless the consumer gives the identity and issuer, so the consumer must be told them. Pinning actions is common practice; I did not measure its effect.

**Consumer checks:** `zarf package verify <package> --certificate-identity-regexp '<identity>' --certificate-oidc-issuer https://token.actions.githubusercontent.com`. A wrong identity fails and the message shows the expected and the actual identity.

**Evidence:** `.github/workflows/release.yml`, `logs/release/v0.1.0-48630396288`, `docs/RESULTS-partC.md`.

## 2. Verify before deploying, with `--verify=always`

**Do:** tell consumers to deploy with `zarf package deploy <package> --verify=always`. Write it with an equals sign; `--verify always` failed with `accepts at most 1 arg(s), received 2`.

**Why:** `pull`, `publish` and `inspect sbom` print "package signature not verified; continuing" and carry on when no verification details are given. In my tests only `deploy --verify=always` refused a tampered package.

**What the signature covers:** `zarf.yaml`, which holds every file checksum. A changed file fails the checksum check, a changed `zarf.yaml` fails the signature check, and a deleted signature fails with `neither bundle nor legacy signature exists`.

**Consumer checks:** deploy a tampered package and expect exit 1 with `signature verification failed`. In my kind run the namespace did not exist afterwards. A good package printed `Verified OK` and two pods became Ready.

**Evidence:** `logs/deploy-kind/`, `docs/RESULTS-kind-and-incremental.md`, `docs/RESULTS-partA.md`.

## 3. Carry extra evidence inside the signed package

**Do:** add evidence files under `attachments:` (v1beta1).

**Why:** an attached file is covered by `checksums.txt`, which sits in the signed `zarf.yaml`, so it cannot be swapped without verification failing. Loose files next to the release have no such link.

**Consumer checks:** edit the attached file and run verification; it fails.

**Evidence:** `logs/evidence-test/`, `docs/RESULTS-evidence.md`.

## 4. Know which digest you pin

**Do:** when you pin an image by digest in `zarf.yaml`, decide whether you mean the index or one platform. `zarf tools registry digest <ref>` resolves a digest, and `zarf package inspect images` shows the reference as written.

**Why:** for `httpd:alpine3.18`, the index digest made Zarf package all seven platforms (124 MB, seven SBOMs). The amd64 manifest digest gave 18.39 MB and one SBOM. An arm64 digest in a package labelled amd64 was accepted without a warning. A digest that does not exist failed at create time.

**Consumer checks:** compare package size and SBOM count with what you expect.

**Limits:** one image, one run on one runner, and I did not deploy the digest-pinned package to a cluster.

**Evidence:** `logs/evidence-test/`, `docs/RESULTS-evidence.md`.

## 5. Check build provenance as a separate step

**Do:** attach GitHub build provenance to the package, and tell consumers to run `gh attestation verify` as well as Zarf's check.

**Why:** `gh attestation verify` accepted the package for the right repository and failed for a wrong repository and for a tampered file. I found no mention of attestations in Zarf's verify and inspect help, and `zarf package verify` did not use it in my test. This is absence of evidence, not proof, so in my setup a consumer who wants both runs both.

**Portability:** a Zarf maintainer said in the project's Slack channel that package verification needs to be portable and embedded in the package itself. `gh attestation verify` is an external check that needs GitHub, so it does not meet that. Carrying provenance inside the package as an attachment is untested. One open problem: GitHub's attestation names the package digest, and adding it to the package changes that digest, so it would probably have to describe the inputs instead.

**Evidence:** `logs/provenance/48771744324`, `docs/RESULTS-provenance.md`.

## 6. Give offline consumers everything they need

**Do:** tell them to carry the Zarf binary, the package file, and the identity and issuer values.

**Why:** verification worked with no network using the trust root built into Zarf, and with a trust root file made by `zarf tools trusted-root create --with-default-services`.

**Consumer checks:** pull with no login, then verify inside a container with `--network none`.

**Limits:** my air-gap run on a shared runner blocks one user and the cluster network, so it approximates a real air gap.

**Evidence:** `logs/partC/48630752967`, `logs/airgap/`, `docs/RESULTS-partC.md`, `docs/RESULTS-airgap.md`.

## Other metadata

| Metadata | Carried by Zarf | Covered by the signature | Interpreted by Zarf |
|---|---|---|---|
| SBOM | yes, generated at create time | yes | read by `inspect sbom` |
| Signature bundle | yes | n/a | verified |
| Scan result (Trivy JSON, as an attachment) | yes, byte-identical | yes: replacing it with an empty result fails verification | no |
| VEX statement (OpenVEX, as an attachment) | yes, byte-identical | yes: changing `under_investigation` to `not_affected` fails verification | no |
| GitHub build provenance | not carried; checked with `gh attestation verify` | n/a | I found no sign that `zarf package verify` uses it |

Zarf accepted attachments that were not valid JSON and a VEX that contradicted the scan, so checking the content is the consumer's job. The VEX in my test is a format example with status `under_investigation`, not an analysis. Evidence: `logs/metadata-test/48971903873/`, `docs/RESULTS-metadata.md`.

## Not tested

A real project's pipeline, a machine truly cut off from the network, registries other than ghcr, multi-component packages beyond the demos, a VEX or scan tool reading the attachments, and whether the transparency log is consulted during offline verification.
