# Zarf v1.1.0 re-run and default init package check
Run 48767620070, `logs/compat-v1.1.0/48767620070/compat.log`. Zarf v1.1.0 on GitHub Actions ubuntu-latest.

## Earlier tests on the newer version
Key-based signing, the three tamper cases and the unsigned and no-key cases gave the same results and messages as on v1.0.1 (see `docs/RESULTS-partA.md`). `inspect sbom` still continues with `WRN package signature not verified`.
A package signed keyless with v1.0.1 (release v0.1.0 of this repo) was pulled and verified by v1.1.0 with the pinned identity: checksum and signature PASSED.

## Default init package, verified as the docs describe
| Step | Exit | Result |
|---|---|---|
| `zarf tools download-init` | 0 | pulled `ghcr.io/zarf-dev/packages/v1beta1/init:v1.1.0` (421 MB). The command has `--api-version` with default `v1beta1`. |
| `zarf package verify` with identity `.../workflows/release.yml@refs/tags/...` (the form in `ref/package-signing.mdx`) | 1 | `no matching CertificateIdentity found ... expected SAN value to match regex "^https://github.com/zarf-dev/zarf/\.github/workflow...` |
| same package, identity `.../workflows/publish-v1beta1-init-package.yml@...` | 0 | checksum and signature PASSED |

So the docs' command fails on this package and a different workflow identity passes. This matches what an applicant reported in zarf-dev/zarf#5743; I reproduced it independently and did not find it first.

## Unexplained
The `zarf.yaml` read from the file downloaded through the `v1beta1` reference printed `apiVersion: zarf.dev/v1alpha1`, `kind: ZarfInitConfig`. I do not know why a v1beta1 reference holds a v1alpha1 definition. It may be intended. I have not investigated.
