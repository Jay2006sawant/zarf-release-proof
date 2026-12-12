# Incremental adoption example
`.github/workflows/incremental-legacy.yml` is a plain pipeline: build a binary, write checksums, publish a pre-release.
`.github/workflows/incremental-with-evidence.yml` is the same file with the build and release jobs unchanged (only the release name differs) and three jobs added: `zarf-evidence` (wrap the existing output in a Zarf package, sign keyless), `zarf-verify` (separate read-only job, pinned identity) and `zarf-publish` (push to ghcr).
The added jobs use `continue-on-error: true`, so a failure in them cannot fail the existing release.
See the diff: `diff .github/workflows/incremental-legacy.yml .github/workflows/incremental-with-evidence.yml`.

Limits: the existing pipeline here is a small invented one (one Go binary). The evidence is added as one block of jobs, not in stages, and it is published to ghcr rather than attached to the GitHub release. I did not test what happens when an evidence job fails.
