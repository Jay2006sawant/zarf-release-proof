# Fact sheet (facts and links only)
Repo: https://github.com/Jay2006sawant/zarf-release-proof

## Runs
| What | Run | Result |
|---|---|---|
| Part A, first try | 48626576375 | failed: gen-key needs a terminal |
| Part A, script(1) fix | 48627024393 | hung, stopped by hand |
| Part A, pty driver v1 | 48627897422 | failed: prompt waited for cursor-position reply |
| Part A, pty driver v2 | 48629364946 | passed, 10 tests logged |
| Release v0.1.0 (keyless) | 48630396288 | build-sign, verify, publish all passed |
| Part C offline | 48630752967 | passed; 6 failure cases failed as expected |
| Kind deploy, first try | 48634216498 | failed: init package not found; `--verify always` syntax |
| Kind deploy | 48634514980 | passed; tampered package refused, good package deployed |
| Incremental (plain vs. evidence) | 48635440129 | all jobs passed |
| Zarf v1.1.0 re-run and init package check | 48767620070 | same results; docs identity fails on the default init package, another identity passes |
| Air-gap deploy, attempts 1 and 2 | 48768033955, 48768360543 | my script bug; Zarf panic from a leaked environment |
| Air-gap deploy on kind | 48768715947 | passed: verify, init and deploy with the Zarf user's network cut; tampered package refused |
| Attachments and digest tests | 48770085317, 48770314882 | results in `docs/RESULTS-evidence.md` |
| Build provenance test | 48772840083 | results in `docs/RESULTS-provenance.md` |
| Scan result and VEX test | 48971903873 | results in `docs/RESULTS-metadata.md` |
| Three-stage incremental example | 49128358595, 49128358617, 49128358556 | all jobs passed in each (`logs/staged-*/*/job-results.txt`); `docs/RESULTS-staged.md` |

Logs: `logs/partA/`, `logs/release/`, `logs/partC/`, `logs/deploy-kind/`, `logs/airgap/`, `logs/evidence-test/`, `logs/provenance/`, `logs/metadata-test/`, `logs/incremental/`, `logs/staged-1/`, `logs/staged-2/`, `logs/staged-3/`. Tables: `docs/RESULTS-partA.md`, `docs/RESULTS-partC.md`.

## What I found
- `zarf tools gen-key` reads its password from a terminal; `COSIGN_PASSWORD` did not help it (run 48626576375).
- Keyless signing in GitHub Actions needs `id-token: write` only in the signing job; the verify job ran with `contents: read` only and passed.
- Verifying with the identity flags works offline, with the embedded trust root and with a created `trusted_root.json`.
- `pull`, `publish` and `inspect sbom` continue with a warning when the signature is not verified.
- A tampered file fails the checksum check before the signature check; a tampered `zarf.yaml` fails the signature check.

- `--verify always` with a space fails; the flag needs `--verify=always`.
- A tampered package was refused by `zarf package deploy --verify=always` before anything reached the kind cluster.
- Adding evidence to a plain pipeline took three added jobs and left the build and release jobs unchanged.

- On v1.1.0 the default init package is signed by `publish-v1beta1-init-package.yml`, not the `release.yml` identity in the docs (already reported upstream as #5743; I reproduced it).

- With the Zarf user's network blocked, `zarf init` from a local init package and a deploy of the signed package both worked with `--verify=always`.

## Not verified / open
- Multi-arch deploys (digest pinning and one arm64 build were tested; see `docs/RESULTS-evidence.md`).
- `--trusted-root` in the air-gap run.
- Whether the Rekor transparency log is consulted during offline verification (not tested).
- Whether the ghcr package is public: the Part C pull ran without a registry login and worked, but I have not checked the package settings.
- Whether Zarf consumes in-toto or SLSA provenance: I found no mention in its verify and inspect help and `zarf package verify` did not use it (`docs/RESULTS-provenance.md`). Absence of evidence, not proof.
- Upstream issue list was not checked for duplicates.
