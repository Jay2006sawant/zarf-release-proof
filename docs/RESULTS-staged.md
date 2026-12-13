# Staged incremental example (3 stages)

Goal: show a maintainer adding the practices to an existing pipeline one step at a time. The pipeline is the plain one in `incremental-legacy.yml` (build a binary, write checksums, publish a pre-release). In all three stages the `build` and `release` jobs are the same; only the release name differs. The added jobs use `continue-on-error: true` so they cannot block the existing release.

| Stage | Workflow | What it adds | Run | Logs |
|---|---|---|---|---|
| 1. Sign | `staged-1-sign.yml` | `zarf-sign`: wraps the binary in a Zarf package and signs it keylessly | 49128358595 | `logs/staged-1/49128358595/` |
| 2. Verify | `staged-2-verify.yml` | Stage 1 plus `zarf-verify`, a read-only job: the pinned identity passes, a wrong identity is refused | 49128358617 | `logs/staged-2/49128358617/` |
| 3. Evidence | `staged-3-evidence.yml` | Stage 2 plus two files (`checksums.txt`, `build-info.json`) carried as `attachments:` and read back | 49128358556 | `logs/staged-3/49128358556/` |

All jobs in all three runs succeeded (`job-results.txt` in each folder). Zarf v1.1.0.

What the logs show:
- Stage 2: `pinned identity exit=0` with `Verified OK`, and `wrong identity exit=1` with `signature verification failed ... no matching CertificateIdentity found`.
- Stage 3: the same two results, and the attachments read back from the package: `checksums.txt` is identical to the pipeline's file, and `build-info.json` holds the commit, run id and workflow.

Limits:
- One tiny binary on one runner, one run per stage. Each stage was run once and passed; I did not test a stage failing.
- The attachments read-back uses `zarf package inspect attachments`, which only warns that the signature is not verified. The signature check is the separate `zarf package verify` step above it.
- Not tested: attaching the evidence to the GitHub release itself, publishing to a registry (the earlier `incremental-with-evidence.yml` does that), and a real project's own pipeline.
- The stages were written by me to match the plain pipeline; they have not been tried by a maintainer.
