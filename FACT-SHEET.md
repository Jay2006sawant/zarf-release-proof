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

Logs: `logs/partA/`, `logs/release/`, `logs/partC/`. Tables: `docs/RESULTS-partA.md`, `docs/RESULTS-partC.md`.

## What I found
- `zarf tools gen-key` reads its password from a terminal; `COSIGN_PASSWORD` did not help it (run 48626576375).
- Keyless signing in GitHub Actions needs `id-token: write` only in the signing job; the verify job ran with `contents: read` only and passed.
- Verifying with the identity flags works offline, with the embedded trust root and with a created `trusted_root.json`.
- `pull`, `publish` and `inspect sbom` continue with a warning when the signature is not verified.
- A tampered file fails the checksum check before the signature check; a tampered `zarf.yaml` fails the signature check.
- GUAC's workflow config produces checksums, cosign bundle, SBOMs, image signatures and SLSA provenance, but no Zarf package. See `docs/GUAC-RELEASE-READ.md`.

## Not verified / open
- Cluster deploy, `zarf init` offline, multi-arch, image by digest.
- Whether the Rekor transparency log is consulted during offline verification (not tested).
- Whether the ghcr package is public (the pull in Part C used no registry login).
- Whether Zarf consumes in-toto or SLSA provenance (unknown).
- Upstream issue list was not checked for duplicates.
