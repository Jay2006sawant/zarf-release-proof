# Part A: key-based signing (Zarf v1.0.1, GitHub Actions ubuntu-latest)
Source: run 48629364946, `logs/partA/run-48629364946.log`. Messages below are copied from that log (ANSI and timestamps removed).

| Test | Exit | Zarf output |
|---|---|---|
| create package | 0 | `writing package to disk path=zarf-package-release-proof-amd64-0.1.0.tar.zst` |
| generate key pair | 0 | needed a pty driver; see failed runs below |
| sign with key | 0 | `Wrote bundle to file .../zarf.bundle.sig` / `package signed successfully` |
| verify signed, correct key | 0 | `checksum verification status=PASSED`, `signature verification status=PASSED` |
| verify unsigned original with key | 1 | `signature verification failed: verification material was provided but the package is not signed` |
| verify signed, no key | 1 | `package was signed with a key; provide --key to verify: no verification material available` |
| inspect sbom, no key | 0 | `WRN package signature not verified; continuing` then `SBOM successfully extracted`; file: `sbom/release-proof/images/httpd_alpine3.18.json` |
| tamper: file in checksums.txt (`images/oci-layout`) | 1 | `expected sha256 of /tmp/zarf-.../images/oci-layout to be 18f079..., found a71262...` |
| tamper: edit `zarf.yaml` | 1 | `signature verification failed: ... invalid signature when validating ASN.1 encoded signature` |
| tamper: delete `zarf.bundle.sig` | 1 | `signature not found: neither bundle nor legacy signature exists` |

## Failed runs kept on purpose
- 48626576375: `zarf tools gen-key` failed: `unable to get password for private key: EOF` (no terminal). Everything after it failed.
- 48627024393: my first fix (script(1)) hung the step; stopped by hand.
- 48627897422: pty driver timed out; the prompt waited for a terminal cursor-position reply.
- 48629364946: fixed driver, all rows above.
