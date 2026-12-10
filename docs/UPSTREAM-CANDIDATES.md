# Possible upstream contributions (candidates only, nothing opened)
Zarf `CONTRIBUTING.md` says: sign off commits (`git commit -s`), GPG-sign commits (unverified commits can't merge), conventional commit PR titles, run `make docs-and-schema` after CLI or schema changes.
Not checked: whether any of these already has an open issue (the issue list was not reachable from my sandbox). Check before doing anything.

1. **`zarf tools gen-key` in CI.** Run 48626576375: `unable to get password for private key: EOF` without a terminal; `COSIGN_PASSWORD` was set and was not used by this command. Idea: docs note, or a non-interactive option. Evidence: `logs/partA/`.
2. **Unverified-signature warnings.** `package pull`, `package publish` and `inspect sbom` continue with `WRN package signature not verified; continuing` for keyless packages when no identity flags are given. Idea: docs that say plainly that these commands do not verify unless asked, and show the verify command to run first. Evidence: `logs/release/v0.1.0-48630396288/publish.log`, Part C row 1.
3. **Checksum error shows a temp path.** `expected sha256 of /tmp/zarf-.../images/oci-layout ...`. Idea: show the path inside the package. Evidence: Part A and C tamper rows.
