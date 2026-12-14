# Registry evidence check: is the index signature also on the amd64 image?

Run 49292518873 (commit `9835378`, Zarf v1.1.0 and cosign from GitHub Actions). Log: [logs/registry/49292518873/registry-evidence.log](../logs/registry/49292518873/registry-evidence.log). Script: [scripts/registry-evidence.sh](../scripts/registry-evidence.sh). Anonymous, read-only requests to public images. An earlier run of the same check (49292088010) failed because of two missing helper functions in my script and is not used here.

## Question

Many images are multi-platform: a tag points to an image index, which points to one manifest per platform. A signature is made for one digest. If it was made for the index, is there also one for the linux/amd64 manifest, which is what a single-platform package keeps and what runs?

## Result

| Image | Index | Signature tag for index | Signature tag for amd64 manifest | `cosign verify` with upstream key: index / amd64 |
|---|---|---|---|---|
| quay.io/jetstack/cert-manager-controller:v1.21.3 | yes | yes | no | pass / fail ("no signatures found") |
| ...-webhook:v1.21.3 | yes | yes | no | pass / fail |
| ...-cainjector:v1.21.3 | yes | yes | no | pass / fail |
| ...-acmesolver:v1.21.3 | yes | yes | no | pass / fail |
| ...-startupapicheck:v1.21.3 | yes | yes | no | pass / fail |
| ghcr.io/zarf-dev/zarf/agent:v1.1.0 | yes | no | no | not verified; a referrers-fallback tag exists for the index only |
| ghcr.io/stefanprodan/podinfo:6.4.0 | yes | yes | no | not verified; a `.sig` tag exists for the index only |

For all seven images the evidence (signature or referrers entry) is stored for the index digest and not for the linux/amd64 manifest digest. For the five cert-manager images, `cosign verify` with upstream's key passes at the index digest and fails with "no signatures found" at the amd64 digest.

## What this means, and what it does not

- A package that keeps only the amd64 manifest, by tag or by that digest, does not carry a signature that verifies for the digest that runs. A consumer would need the index digest to check it.
- The cert-manager package in [zarf-cert-manager-release](https://github.com/Jay2006sawant/zarf-cert-manager-release) pins the digest that `zarf tools registry digest` returns for the tag. The check above resolves the same tag to the index digest, so I expect that package to pin the index. I did not inspect the built package for this in this run, so treat it as likely, not shown.
- This does not say the images are unsigned. They are signed, at the index.
- I did not verify the Zarf agent or podinfo signatures, only look for them. I did not look at the OCI Referrers API directly, only the `.sig` tag and the referrers-fallback tag, and I checked one version of each image on one day.
- This is related to the index-evidence ideas in Zarf's proposals, but I have read only ZEP-0050 and not the later proposal, so I do not claim to match it.
