# GUAC release workflow, read-only
Source: `guacsec/guac` shallow clone of the default branch on 2026-12-10/11, files `.github/workflows/release.yaml` and `.goreleaser.yaml`. I read the workflow files only. I did **not** look at the actual release page, so what a release really contains is "not seen". No contact with anyone.

| Evidence | Configured in workflow? | How a consumer would verify (from config) | Gap / not seen |
|---|---|---|---|
| Checksums file | yes (`checksum` in goreleaser) | `sha256sum -c` | verification instructions not seen in the repo's markdown files |
| Cosign keyless bundle over the checksums | yes (`signs`: `cosign sign-blob --bundle`) | `cosign verify-blob --bundle` with identity flags | exact identity/issuer to pin not documented where I looked |
| Per-binary SPDX SBOM | yes (`sboms`) | read the file | not seen: whether it is signed |
| Container image signature | yes (`docker_signs`, `cosign sign`) | `cosign verify` | not seen |
| Container SBOM (Trivy, attached with cosign) | yes (`sbom-container` job) | `cosign download sbom` | not seen |
| SLSA provenance, binaries and container | yes (`slsa-github-generator` generic and container, v2.1.0) | `slsa-verifier` | not seen |
| Zarf package | no | n/a | **no Zarf package in the release workflow**: this is the integration gap the mentorship targets |

Observation: the workflow already produces many kinds of evidence. What I could not find is a consumer-facing page that tells someone which command checks which file. That is a documentation and packaging gap, stated with the limits above.
