# Scan results and VEX statements as package attachments

Zarf v1.1.0, key-signed package, one run on a GitHub-hosted runner. Script: `scripts/metadata-test.sh`. Workflow: `.github/workflows/metadata-test.yml`. Log: `logs/metadata-test/48971903873/metadata.log`.

## What I attached

- **Scan result:** Trivy 0.77.0 (`ghcr.io/aquasecurity/trivy:latest`, image digest `sha256:6c905f47...`) JSON output for `httpd:alpine3.18`, HIGH and CRITICAL only. It found 18 findings; the first was CVE-2024-6119.
- **VEX statement:** an OpenVEX v0.2.0 document I wrote with `jq` for that CVE. Its status is `under_investigation`, because I did not analyse the CVE and did not want a statement I could not stand behind.
- Both go under `attachments:` in a v1beta1 `zarf.yaml`.

## Results

| Case | Result |
|---|---|
| Create, sign with a key, verify | `Verified OK`; checksum and signature status PASSED |
| `zarf package inspect attachments` on the signed package | Extracts to `release-proof-metadata-documentation/`; `scan.json` and `openvex.json` are byte-identical to the originals (`cmp`) |
| Read the metadata back with `jq`, no Zarf | 18 findings; `{"cve":"CVE-2024-6119","status":"under_investigation"}` |
| `scan.json` replaced by `{"Results":[]}` (hides every finding) | Verify fails: `expected sha256 of .../attachments/scan.json to be 9cdf85..., found b9c6bb...` |
| VEX status changed to `not_affected` | Verify fails with the same kind of checksum message for `openvex.json` |
| Attachments that are not valid JSON | `zarf package create` succeeds (exit 0) |
| A VEX that says `not_affected` for a CVE the scan lists | `zarf package create` succeeds (exit 0) |

## What this shows

- Zarf carries the files unchanged, and the signature covers them, so a scan result or a VEX statement cannot be swapped or edited after signing without verification failing.
- Zarf does not read, validate or connect them. It accepted invalid JSON and a VEX that contradicts the scan. A consumer who wants those checks has to run them (for example with `jq`, or a VEX tool).
- Without `--key`, `inspect attachments` on a key-signed package printed `package signature not verified; continuing` and extracted anyway, so extraction is not itself a verification step.

## Limits

- One run, one image, one runner, and a key-signed package rather than keyless.
- Trivy was `latest`, not pinned; the version is in the log.
- The VEX statement is a format example, not a security analysis.
- I did not test a VEX or scan tool reading these files, and I did not deploy the package.
