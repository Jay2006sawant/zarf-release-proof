# Evidence inside the package, and image digest pinning

Zarf v1.1.0 on a GitHub-hosted runner. Script: `scripts/evidence-test.sh`.
Workflow: `.github/workflows/evidence-test.yml`.
Logs: `logs/evidence-test/48770085317/` and `logs/evidence-test/48770314882/`.

## 1. `attachments:` (v1beta1)

A top-level `attachments:` map puts files under `attachments/` in the package.

| Case | Result |
|---|---|
| Attachment inside a key-signed package | `zarf package verify` passes |
| `evidence.json` edited after signing | Fails: `expected sha256 of .../attachments/evidence.json to be ..., found ...` |
| `zarf package inspect attachments` | Works. The help text says "documentation" and it extracts to `<name>-documentation`, so it looks like an alias of `inspect documentation`. |
| Same command on an unsigned package | Prints `package signature not verified; continuing` and carries on |

Meaning: evidence carried as an attachment is covered by `checksums.txt`, and `checksums.txt` sits in the signed `zarf.yaml`. So the evidence cannot be swapped without verification failing.

## 2. Digest pinning

| Reference in `zarf.yaml` | Package size | SBOMs |
|---|---|---|
| `httpd:alpine3.18` (tag) | 19.49 MB | 1 |
| `httpd:alpine3.18@<index digest>` | 124 MB | 7 (all platforms) |
| `httpd:alpine3.18@<amd64 manifest digest>` | 18.39 MB | 1 |
| `httpd:alpine3.18@<arm64 manifest digest>`, package labelled amd64 | 18.44 MB | 1 |
| Index digest, built with `-a arm64` on an amd64 runner | 124 MB | 7 |
| Digest that does not exist | Fails: `unable to fetch registry image ...@sha256:000...` | |

Observations:
- Pinning by the index digest makes Zarf package every platform in the index.
- Pinning the per-platform manifest digest gives a single-platform package.
- Zarf did not check that a per-platform digest matches the package architecture. An arm64 image went into an amd64-labelled package without a warning.
- `zarf tools registry digest <ref>` resolves a digest.
- `zarf package inspect images` shows the pinned reference as written.

## Limits
- One image, one run on one runner.
- I did not deploy the digest-pinned package to a cluster.
- Whether Zarf is meant to behave this way is a question for the maintainers; I have not asked.
