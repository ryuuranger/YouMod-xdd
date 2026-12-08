# Private AltStore auto-update

The GitHub Actions build workflow checks source revisions every two hours and produces the `YouMod-xdd-tweaks` artifact only. No proprietary IPA is published by this repository.

The companion personal updater (delivered as `YouMod-xdd-AutoUpdate.zip`) runs on your own computer: it selects a successful build artifact, checks its checksum, follows the MountainofPenguin YouMod release feed (or a user-supplied local base), packages the IPA, verifies archive integrity, reads app metadata and permissions, and atomically writes a versioned AltStore Classic `apps.json`. It retains the previous published version on build failure. The source is hosted only on loopback through Tailscale Serve, never Funnel.

## Setup

1. Install Python 3.12+, GitHub CLI, and Tailscale. Sign into Tailscale on the computer and iPhone.
2. Run `tailscale serve --bg http://127.0.0.1:8765` in an administrator terminal on Windows. Enable MagicDNS and HTTPS if prompted. Use the private HTTPS URL displayed by Tailscale.
3. Extract the companion updater ZIP, run `START.cmd`, authenticate GitHub CLI, and enter the private HTTPS URL.
4. After publication, add the same URL plus `/apps.json` in AltStore Classic > Browse > Sources. The computer and Tailscale must be running. AltStore still signs and installs the application; updates may require a tap.

The generated IPA and source are structurally tested with the existing V2 base and artifact; end-to-end serving, installation and future upstream compatibility have not been verified. Keep the known-good IPA for rollback. A private HTTPS source URL is unique to the user's device and cannot exist before the user's hosting setup.

## Cloud release option (no PC)

The separate [Publish authorized AltStore build](https://github.com/ryuuranger/YouMod-xdd/actions/workflows/publish.yml) workflow checks for changes every two hours and after successful tweak builds. It verifies the artifact digest, packages a compatible authorized base, validates the IPA, generates the AltStore manifest, then publishes a release and commits the manifest. The release step is disabled by default.

Configure repository Actions variables under Settings > Secrets and variables > Actions > Variables:

- XDD_BASE_FEED_URL: HTTPS AltStore-style feed containing exactly one compatible app that you are authorized to redistribute, including its version download URL and size.
- XDD_ICON_URL: HTTPS URL of an icon you can use.
- XDD_DISTRIBUTION_AUTHORIZED: true only when redistribution of the base and its components is authorized.

Once these are configured, run publish.yml manually. The source URL becomes available only after the first successful publication and commit of apps.json. No IPA has been published by this setup, and the cloud workflow has not yet been tested end-to-end. The original private personal updater remains an alternative.
