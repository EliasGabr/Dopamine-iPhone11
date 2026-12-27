# Dopamine for iPhone 11 (iPhone12,1), iOS 27.2.1 (24B156)

Fork of [sijan2/Dopamine](https://github.com/sijan2/Dopamine) (`3.x`, based on tqmane/Dopamine 4.x) ported to the iPhone 11 on iOS 27.2.1 (`24B156`).

**Status: builds successfully in CI, not yet tested on a physical iPhone 11.**

## What was changed for iPhone12,1 / 24B156

- `Application/Dopamine/Exploits/Terminus/krw/krw.m`
  - Added the `iphone12,1-24B156` socket carrier targets, derived from the exact iPhone 11 27.2.1 (`n104ap`, `kernelcache.release.iphone12b`) kernelcache and verified against the kernel's process-hash, physical-aperture, and socket code references.
  - Routed the socket carrier setup reads for `iphone12,1-24B156` through the bulk `host_statistics64` session, matching the other 24B156 A13 profiles.
- `Application/Dopamine/Exploits/momentarius/momentarius.c`
  - Enabled the exact page-table-walk SPTM bypass path for `iPhone12,1` on `24B156`.
- `HOST_VM_INFO64` layout pinned locally (from upstream commit `f6d7233`) so Terminus builds with the Xcode 26 SDK headers while keeping the iOS 27 kernel ABI.
- `.github/workflows/build.yml` builds the IPA on GitHub Actions.

## Build

The GitHub Actions workflow runs on `macos-15` with Xcode 26.3 and produces `Application/Dopamine.ipa` as the `Dopamine-iPhone11-27.2.1` artifact. Push to `main`/`3.x` or run the workflow manually.

## Install

The IPA is ad-hoc signed like a normal Dopamine release. To install on a stock iPhone 11 you need to re-sign it with your own certificate or Apple ID using a sideloading tool (Sideloadly, AltStore/SideStore, ESign/Feather, etc.).

This is a jailbreak; use a device you can restore and keep a backup.
