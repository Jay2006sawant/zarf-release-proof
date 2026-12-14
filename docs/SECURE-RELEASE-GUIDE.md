# Secure release guide for Zarf packages (draft)

Status: a draft written from the tests in this repo, not a finished guide. Each practice below says what to do, why, how a consumer checks it, and which test or log supports it. Anything I did not test is in the last section.

Tested with Zarf v1.0.1 and v1.1.0 on GitHub Actions and ghcr. The cert-manager results (in a separate repo) are from v1.1.0 only.

## The six practices

| # | Practice | Evidence |
|---|---|---|
| 1 | Sign in CI, keyless, and publish the signer identity | `release.yml`, `logs/release/`, `docs/RESULTS-partC.md` |
| 2 | Consumers verify before deploying, with `--verify=always` | `logs/deploy-kind/`, `docs/RESULTS-kind-and-incremental.md` |
| 3 | Carry extra evidence inside the signed package | `logs/evidence-test/`, `docs/RESULTS-evidence.md` |
| 4 | Know which digest you pin | `logs/evidence-test/`, `docs/RESULTS-evidence.md`; cert-manager runs 49096054032 and 49098730011 in `zarf-cert-manager-release` |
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

## How a project can structure its releases

This section turns the tests above into a checklist for a project that ships deployable software. Each line says whether I tested it. The "related" column points at published guidance I read once on 13 Dec 2026; it is a reading of how they relate, not a claim that any of them is met.

| Release step | What to do | Tested here? | Related published guidance |
|---|---|---|---|
| One identifier per release | One version, used for the git tag, the Zarf package version and the OCI tag, so a consumer can ask for exactly one release. | Tag-based OCI versions on ghcr, yes. Tag immutability and re-pushed tags, no. | OpenSSF Best Practices `version_unique`; `version_tags` and `version_semver` are only suggested |
| Build and publish from CI | Build, sign and publish in a workflow, not from a laptop. Give the signing job the only `id-token: write`. | Yes (practice 1) | Scorecard "Packaging" and "Token Permissions" |
| Say how to verify, in the release notes | Put the package location, the signer identity and issuer, and the exact `zarf package verify` command in the notes. | Verification with the identity: yes. Release notes themselves: no. | OpenSSF Best Practices `release_notes` and, at silver, `signed_releases` ("a documented process explaining to users how they can obtain the public signing keys and verify the signature(s)") |
| Publish the evidence with the package | SBOM inside the package, extra evidence as `attachments:`, provenance as a separate check (practices 3 and 5). | Yes, with the limits in those practices | in-toto and SLSA describe formats for this kind of evidence; Zarf's attachments are plain files, not in-toto statements |
| Say which signer ref to trust | A keyless identity ends in the git ref that ran the workflow, so a consumer pins either `refs/heads/main` or a `refs/tags/...` pattern. | I only ran from `main`. A tag-triggered run was not tested. | none found |
| Offline consumers | List what has to travel together: the package, the Zarf init package, the identity and issuer values, and the trust root if it is not the default (practice 6). | Yes (practice 6) | none found |

### Example: release notes for the cert-manager package

This is a template, filled in with values from run 49098730011 of [zarf-cert-manager-release](https://github.com/Jay2006sawant/zarf-cert-manager-release). That repository publishes a practice package, not a supported one, and it has no git tag release, so the notes below are what I would write, not notes I published. Each value in it comes from the committed logs.

````
## cert-manager v1.21.3 (Zarf package)

Package:  ghcr.io/jay2006sawant/zarf-cert-manager-release/packages/cert-manager:v1.21.3
Signed by: https://github.com/Jay2006sawant/zarf-cert-manager-release/.github/workflows/release.yml@refs/heads/main
Issuer:    https://token.actions.githubusercontent.com

Verify before you deploy:
  zarf package verify <package> \
    --certificate-identity "<Signed by, above>" \
    --certificate-oidc-issuer "<Issuer, above>"
  zarf package deploy <package> --verify=always ...   (the same two flags are needed)

What is inside:
  - cert-manager chart v1.21.3 and 5 images, each pinned by digest
  - SBOMs for the images
  - upstream-evidence (evidence.json): the digest of each image, and that upstream's cosign
    signature (static key, no transparency log) and the chart's PGP signature passed
    before packaging

What was checked, and what was not:
  - Checked in CI: upstream signatures, package signature, tampered package refused
  - Checked on kind: deploy with --verify=always, a test Certificate issued
  - Not checked: other Kubernetes distributions, upgrades, other platforms
````

How a consumer finds each piece: the package location is the OCI reference, the signer identity and issuer come from the notes, and the evidence is read from inside the package after the signature has been verified, so it is covered by the same signature. Offline, they also bring the init package for the same Zarf version (practice 6).

What this example does not show: it has no git tag or GitHub Release, so a consumer cannot yet find the notes by version. Whether the notes can be generated from the package itself is untested.

What I would still ask the mentors: which of these belong in guidance for a project that does not use Zarf at all, since the program says the guidance should work across release tooling.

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

**A second finding, from a real deployment.** When a package lists an image as `name:tag@digest`, Zarf v1.1.0 pushes it to the in-cluster registry by digest only: `ImageTransformHost` in `src/pkg/transform/image.go` rewrites an image reference that has a digest to the registry host plus the digest. If the Helm chart still asks for the tag, the pod cannot pull it. In the cert-manager example the pods stayed in `ImagePullBackOff`, and the registry answered `NAME_UNKNOWN` when asked for the image's tags. Giving the chart the same digests (cert-manager's `image.digest` values) fixed it, and the pods then ran `...@sha256:...` images. So: if you pin by digest in the package, make the workload ask for the digest too. Evidence, in the `zarf-cert-manager-release` repo: `logs/release/49096054032` (failure) and `logs/release/49098730011` (working).

**Limits:** the `httpd` result is one image on one runner and was not deployed. The cert-manager result is one chart, one version and one runner, on kind only.

**Evidence:** `logs/evidence-test/`, `docs/RESULTS-evidence.md`.

## 5. Check build provenance as a separate step

**Do:** attach GitHub build provenance to the package, and tell consumers to run `gh attestation verify` as well as Zarf's check.

**Why:** `gh attestation verify` accepted the package for the right repository and failed for a wrong repository and for a tampered file. I found no mention of attestations in Zarf's verify and inspect help, and `zarf package verify` did not use it in my test. This is absence of evidence, not proof, so in my setup a consumer who wants both runs both.

**Portability:** a Zarf maintainer said in the project's Slack channel that package verification needs to be portable and embedded in the package itself. `gh attestation verify` is an external check that needs GitHub, so it does not meet that. Carrying provenance inside the package as an attachment is untested. One open problem: GitHub's attestation names the package digest, and adding it to the package changes that digest, so it would probably have to describe the inputs instead.

**Evidence:** `logs/provenance/48771744324`, `docs/RESULTS-provenance.md`.

## 6. Give offline consumers everything they need

**Do:** tell them to carry the Zarf binary, the package file, and the identity and issuer values. To deploy (not only verify), they also need the Zarf init package for the same Zarf version, and the identity of the workflow that signed it. In the air-gap runs `zarf init` was run from a local init package with `--verify=always` and a pinned identity, and the package could not be deployed to the cluster without it.

**Why:** verification worked with no network using the trust root built into Zarf, and with a trust root file made by `zarf tools trusted-root create --with-default-services`.

**Consumer checks:** pull with no login, then verify inside a container with `--network none`.

**Limits:** my air-gap run on a shared runner blocks one user and the cluster network, so it approximates a real air gap. I also did not test finding the package from a project's release page or notes: in my runs the consumer was given its address.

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

## How the six practices relate to published guidance

I read each page below once on 13 Dec 2026. "Related" means the topic overlaps; it does not mean a practice meets a requirement, and I have not assessed any SLSA level.

| Practice | Related published guidance | How it relates |
|---|---|---|
| 1. Sign in CI, keyless, publish the identity | [OpenSSF Best Practices criteria](https://www.bestpractices.dev/criteria): `signed_releases`; [OpenSSF Scorecard](https://scorecard.dev/): "Signed Releases" | Both ask whether releases are cryptographically signed. The criteria also ask for a documented way to verify. My practice publishes an identity and issuer in place of a public key. |
| 2. Verify before deploying | [SLSA build track](https://slsa.dev/spec/v1.0/levels) | SLSA says consumers should know what provenance to expect and compare each artifact against it. My consumer check pins the signer identity, which is a check on the signature, not on provenance. |
| 3. Evidence inside the signed package | [in-toto Statement](https://raw.githubusercontent.com/in-toto/attestation/main/spec/v1/statement.md) | An in-toto statement names its subject by digest and has a typed predicate. My attachments are plain files covered by Zarf's signature, so they are a simpler mechanism. Whether Zarf could carry in-toto statements is untested. |
| 4. Know which digest you pin | [OpenSSF Scorecard](https://scorecard.dev/): "Pinned Dependencies" | Both are about pinning what you depend on. Mine is narrower: which digest (index or platform), and the digest-versus-tag finding above. |
| 5. Check build provenance separately | [SLSA build track](https://slsa.dev/spec/v1.0/levels) | SLSA defines build provenance and levels L1 to L3. I checked GitHub's attestation with `gh attestation verify` and did not assess a level. |
| 6. Offline consumers | none found | I did not find published guidance on what must travel together for an offline verification. That is Goal 3 in the program text. |

## Not tested

A real project's pipeline, a machine truly cut off from the network, registries other than ghcr, multi-component packages beyond the demos, a VEX or scan tool reading the attachments, whether the transparency log is consulted during offline verification, and a release triggered by a git tag. Tested only for signature tags, not for SBOMs or attestations: whether the evidence stored for an image index also exists for the single-platform digest a package keeps ([RESULTS-registry.md](RESULTS-registry.md): it did not, for 7 of 7 images). Not tested: how a consumer finds image evidence through the OCI Referrers API itself. ZEP-0050 in zarf-dev/proposals describes SBOM retrieval and publication through referrers; I have read it but did not test it. A later proposal on index evidence is not yet read.
