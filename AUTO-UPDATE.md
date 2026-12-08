# Private AltStore auto-update

The GitHub Actions build workflow checks source revisions every two hours and produces the `YouMod-xdd-tweaks` artifact only. No proprietary IPA is published by this repository.

The companion personal updater (delivered as `YouMod-xdd-AutoUpdate.zip`) runs on your own computer: it selects a successful build artifact, checks its checksum, follows the MountainofPenguin YouMod release feed (or a user-supplied local base), packages the IPA, verifies archive integrity, reads app metadata and permissions, and atomically writes a versioned AltStore Classic `apps.json`. It retains the previous published version on build failure. The source is hosted only on loopback through Tailscale Serve, never Funnel.

## Setup

1. Install Python 3.12+, GitHub CLI, and Tailscale. Sign into Tailscale on the computer and iPhone.
2. Run `tailscale serve --bg http://127.0.0.1:8765` in an administrator terminal on Windows. Enable MagicDNS and HTTPS if prompted. Use the private HTTPS URL displayed by Tailscale.
3. Extract the companion updater ZIP, run `START.cmd`, authenticate GitHub CLI, and enter the private HTTPS URL.
4. After publication, add the same URL plus `/apps.json` in AltStore Classic > Browse > Sources. The computer and Tailscale must be running. AltStore still signs and installs the application; updates may require a tap.

The generated IPA and source are structurally tested with the existing V2 base and artifact; end-to-end serving, installation and future upstream compatibility have not been verified. Keep the known-good IPA for rollback. A private HTTPS source URL is unique to the user's device and cannot exist before the user's hosting setup.
