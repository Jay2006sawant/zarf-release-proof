# Build provenance for a Zarf package

Zarf v1.1.0, `actions/attest-build-provenance`, `gh attestation verify`.
Workflow: `.github/workflows/provenance.yml`. Log: `logs/provenance/48771744324/provenance.log`.

| Case | Result |
|---|---|
| `gh attestation verify <package> --repo <this repo>` | Passes |
| Same package, `--repo zarf-dev/zarf` | Fails (404, no attestation for that repo) |
| Package with one byte appended | Fails (404, no attestation for that digest) |
| `zarf package verify` on the attested but unsigned package | Fails: package is not signed |
| Zarf help for `package verify` and `package inspect` | No mention of attestation, provenance, SLSA or in-toto |

Meaning: GitHub provenance and Zarf signing are two separate checks. Zarf does not read the attestation, so a consumer who wants both has to run both.

Notes: the first two attempts failed (repo was private, then a 500 from the Sigstore transparency log). The third passed.
