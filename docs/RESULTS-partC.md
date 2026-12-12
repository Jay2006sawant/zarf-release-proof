# Part C: consumer pull and offline verification
Source: run 48630752967, `logs/partC/48630752967/part-c.log`. Package signed keyless by release run 48630396288 (tag v0.1.0).
"Offline" = `docker run --network none` (the run first confirmed `getent hosts github.com` gives `NO-NETWORK`).

| Test | Where | Exit | Zarf output |
|---|---|---|---|
| pull `oci://ghcr.io/jay2006sawant/packages/release-proof:0.1.0` | online | 0 | `WRN package signature not verified; continuing`, then `package downloaded successful` |
| verify, pinned identity | online | 0 | `signature verification status=PASSED` |
| verify with explicit `--trusted-root` (from `zarf tools trusted-root create --with-default-services`) | offline | 0 | `verification complete status=SUCCESS` |
| verify, embedded trust root (no flag) | offline | 0 | `verification complete status=SUCCESS` |
| tampered file in checksums.txt | offline | 1 | `expected sha256 of .../images/oci-layout to be ..., found ...` |
| tampered `zarf.yaml` | offline | 1 | `invalid signature when validating ASN.1 encoded signature` |
| missing `zarf.bundle.sig` | offline | 1 | `neither bundle nor legacy signature exists` |
| wrong identity | offline | 1 | `no matching CertificateIdentity found ... expected SAN value to match regex "^https://github.com/someone-else/other/.*$", got "https://github.com/Jay2006sawant/zarf-release-proof/.github/workflows/r...` |
| bad trust root `{}` | offline | 1 | `loading trusted root: unsupported TrustedRoot media type: ` |
| no identity flags | offline | 1 | `package was signed with keyless method; provide --certificate-identity + --certificate-oidc-issuer to verify` |

Kit contents: `zarf` binary (205 MB), the signed tarball (18 MB), `trusted_root.json` (5.8 KB), `IDENTITY.txt`.

Not tested in this run: transparency-log (Rekor) checks beyond what `verify` does by default, multi-arch. Deploying to a cluster and `zarf init` are covered in `docs/RESULTS-kind-and-incremental.md` and `docs/RESULTS-airgap.md`.
