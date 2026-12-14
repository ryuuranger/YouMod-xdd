# YouMod-xdd — Playback Enhancements

An independently maintained iOS tweak customization project by ryuuranger, focused on adjustable video volume and extended playback speed. It builds on [Tonwalter888/YouMod](https://github.com/Tonwalter888/YouMod), the upstream tweak projects credited below, and the update model of [MountainofPenguin](https://github.com/MountainofPenguin/Altstore-Repository).

## Project scope and attribution

This repository maintains custom patches, build scripts and integration tooling. Original upstream components remain the work of their respective authors and are subject to their own licenses. YouMod-xdd is unofficial and is not affiliated with Google or YouTube. It does not claim ownership of the original YouTube application or distribute its proprietary IPA. Public distribution of a complete modified app requires permission to redistribute all included components.

## Features in this experimental build

- [YouSpeed](https://github.com/PoomSmart/YouSpeed): extended rates including 2.5x, 3x, 3.5x and 4x, with a 4x ceiling.
- [VolumeBoostYT](https://github.com/irum0320/VolumeBoostYT): independent video gain, modified to cap linear gain at 3000%; optional right-edge swipe then vertical drag (off by default, enabled independently in VolumeBoostYT settings), plus a speaker button in the video overlay and a Video volume row in VolumeBoostYT settings. The new panel has a 0–3000% slider, quick presets (100%, 200%, 500%, 750%, 1000%, 1500%, 2000%, 3000%) and remembers the last selected gain (first launch defaults to 100%). The new UI is experimental.
- [YTVideoOverlay](https://github.com/PoomSmart/YTVideoOverlay): dependency for the speed control.
- Existing YouMod base is kept unchanged. Its upstream source revision is tracked and archived, but the base itself is not compiled by this workflow.

## Download independent playback tweaks

See [Releases](https://github.com/ryuuranger/YouMod-xdd/releases) for compiled tweak packages and accompanying source snapshots, patches and checksums once the release workflow succeeds. These are not installable IPAs. The full-app publication workflow remains separate and requires authorized redistribution.

## Automated build

Open [Actions](https://github.com/ryuuranger/YouMod-xdd/actions/workflows/build.yml), select **Build playback add-ons**, then **Run workflow**. The workflow also checks upstream source revisions every two hours and compiles when revisions or build configuration change. GitHub schedules may be delayed. The cache is a best-effort build deduplication mechanism, not a permanent release record. Manual runs always rebuild.

After a successful run, download **YouMod-xdd-tweaks** in Artifacts. It contains compiled .deb packages, upstream source archives, local patches and exact upstream revisions. This is not an installable IPA.

## Local integration

Use your own compatible and lawfully obtained iOS base. The MountainofPenguin build may already contain YouMod, VolumeBoostYT or YTVideoOverlay. Inspect the base and do not install a second copy of the same tweak; replace the existing version using a compatible local packaging tool or start with a clean compatible base. Use the original YouMod bundle if already present. YouSpeed requires YTVideoOverlay. Enable More Speed in YouSpeed settings. Avoid overlapping gesture/speed hooks.

Sign the resulting app with your existing AltStore setup. No proprietary IPA is uploaded here and no public AltStore feed is currently generated. The separate cloud publication workflow is gated on authorized redistribution and has not yet been tested end-to-end.

## Verification checklist

- Compile all packages; confirm expected .deb files and review the patches.
- Test installation on a device and check app launch and login.
- Test 1x, 2.5x, 3x, 3.5x and 4x; some streams may reject higher playback rates.
- Test independent audio gain starting at 100%, then increase in small steps; reduce immediately if it clips or distorts. A 3000% multiplier is not a guarantee of safe listening volume.
- Test during a video call. iOS may attenuate or interrupt media during calls; the tweak does not guarantee overriding audio routing or call session restrictions.
- Verify app restart restores the last selected gain; select 100% to reset. Check the speaker button and the settings row. Verify that swipe does not intercept touches by default, can be enabled separately, and disabling swipe does not reset gain. A DSP limiter is not implemented by this patch.

Patches deliberately fail if upstream source changes unexpectedly. Review upstream changes and adapt the patch rather than silently applying it to unknown code. Build/device compatibility is experimental. Upstream licenses apply; corresponding upstream source and patches accompany the builds.
