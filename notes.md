# Notes (what each part showed; edit into your own words before using)

## Part A: key-based signing
Zarf v1.0.1 created the test package, signed it with a key, and verified it. Signing writes `zarf.bundle.sig` into the package, and `zarf.yaml` is what the signature covers. `zarf.yaml` holds the checksums of the other files, so changing any file breaks either the checksum check (file changed) or the signature (`zarf.yaml` changed). The tamper rows show both. The surprise was `zarf tools gen-key`: it wanted a terminal and my password variable did not help, which cost three failed runs. I still do not know whether that is intended or a gap.

## Part B: keyless release
On a tag push, one job signed the package using the workflow's identity token, and a separate job with read-only permissions verified it against a pinned identity before a third job published it. The signing log printed the identity that was recorded in the certificate, the workflow path at the tag. That string is what a consumer pins. It passed the first time, so I have no failure story for this part and should not invent one.

## Part C: offline
I built a folder with the Zarf binary, the signed package, and the identity values, then ran verification in a container with no network. It passed both with the trust root built into Zarf and with a trust root file I created. All six broken cases failed with different messages. I did not test whether the transparency log is checked in this mode, so I should say I do not know.

## Things I am unsure about
- Why `pull`, `publish` and `inspect sbom` continue with a warning instead of verifying.
- Whether the package is public on ghcr.
- Everything in the "not verified" list in FACT-SHEET.md.

## Evidence and digests (v1.1.0)
- Attachments are covered by checksums.txt, so editing one fails verification.
- Index-digest pin packages all 7 platforms (124 MB); per-platform digest gives 18 MB.
- A per-platform digest of the wrong architecture was accepted without a warning.
See docs/RESULTS-evidence.md.
