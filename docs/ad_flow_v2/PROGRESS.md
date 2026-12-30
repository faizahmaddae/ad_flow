# PROGRESS — ad_flow

The full history (v2 → v5, phases 1–33) is in
[archive/PROGRESS_v2-v5.md](archive/PROGRESS_v2-v5.md); the original v2 build
plan in [archive/PLAN_v2.md](archive/PLAN_v2.md). The review that drove 5.5.0
and 6.0.0 is [REVIEW_2026-11.md](REVIEW_2026-11.md).

## Current phase

**Phase 36 — the default ATT primer passes App Review (2026-12-30)** —
**not released** (ADR-092). `AttExplainerContent()` now says "Continue" and
argues for nothing; it said "Got it", which App Review rejects (Guideline
5.1.1(iv)). Branches `fix/att-primer-neutral-default` (6.x) and
`fix/att-primer-neutral-default-5.x`; the CHANGELOG entry is "Unreleased" on
both. Next step: the maintainer decides on the release (6.1.1 / 5.6.1), then
PRs into `main` and `5.x` and the tags.

## Previous phase

**Phase 35 — 6.1.0 / 5.6.0: ad clicks reach the app (issue #21,
2026-12-12)** — **shipped and published 2026-12-14** (ADR-088…091). 6.1.0
(the click hook, both native template slots, the google_mobile_ads `^9.3.0`
floor): PR #23 squash-merged into `main` as `683f3b5`, tag `v6.1.0`, on
pub.dev (latest). 5.6.0 (the click hook and the floor, back-ported from tag
`v5.5.0`; every app is still on `^5.x`): PR #22 squash-merged as `09269de`
into `5.x`, a new maintenance branch cut at `v5.5.0` whose `ci.yml` also runs
on `5.x`; tag `v5.6.0`, on pub.dev. Both via the tag-triggered `publish.yml`.
Each tag went on once its merge commit's `ci`, `pana` and `example-build-ios`
were green (the tree byte-identical to the PR head that had passed all four
jobs); `example-build` went green 1–2 minutes later, before pub.dev
published (14:37 UTC). No native fix on 5.x: none of the nine apps shows a
native ad (grepped 2026-12-13).

1. `AdFlow.onAdClicked` + `AdClickEvent` (`slot`, `adUnitId`, `isFullScreen`,
   `responseId`, `adSourceName`): every click the SDK records, all six
   formats, isolated through `guardedCallback`. The full-screen engine used to
   drop the click; banner/native used it only for the ADR-042 latch.
2. Tests: `test/facade/click_hook_test.dart` (13; neuter-checked: without any
   click dispatch 11 of 13 fail), `test/core/ad_click_event_test.dart`,
   isolation tests in `error_containment_test.dart` /
   `async_callback_containment_test.dart` / `callback_guard_test.dart`, and a
   click-count invariant in the interstitial and banner fuzz (neuter: 17 and 9
   of 24 seeds fail). 654 tests on 6.1.0 (687 on the 5.6.0 branch).
3. Docs: README §6 (hook + click guard), CHANGELOG, ADR-088, the example logs
   clicks; `public_api_test` pins 69 types.

4. google_mobile_ads 9.3.0 (2026-12-09, after main's last green CI) needs
   iOS SDK `~> 13.13`; the example's `Podfile.lock` pinned 13.11.0, so
   `example-build-ios` would have failed on the PR. Lock updated (`pod update`
   of the two pods), example built for the iOS simulator. RESEARCH §1 has 9.3.0.

5. Independent review + device check (ADR-088 addendum): no blocker. Fixed:
   typed-`Future` callback rejections escaped `guardedCallback`; guard advice
   completed (`showAtLaunch`, `disableAds`, re-apply per `initialize`);
   `AdClickEvent` is `final` and has `responseId`; more tests. Repeat clicks
   on one ad verified on the iOS simulator (2 + 2 clicks reported).

6. Second check before release (2026-12-13, ADR-088 second addendum):
   Android emulator (API 37.1, plugin 9.3.0), 6.1.0 and 5.6.0 examples —
   banner 2 of 2, interstitial 2 of 2, native 1 of 1 clicks reported,
   `show()` completed on the close. A second independent review: no
   blocker; README `enableAds()` coordination, `safeUnawaited`'s latent
   `catchError`, two test gaps and one vacuous assertion fixed. Both
   examples build (APK, iOS simulator); CI's Flutter 3.50.3 / Dart 3.14.3
   are hotfixes with no analyzer or formatter change.

7. Medium native template no longer cut off (ADR-089, branch
   `fix/native-medium-cta` on top of `feat/on-ad-clicked`): the slot is 350
   on Android (Google's template is 350 dp at any width; 320 cut its button
   to ~10 dp) and `width × 9/16 + 181` on iOS (a 16:9 media view of the
   width; a 320 slot broke the layout on wide screens).
   `NativeAdController.reservedHeightFor(width)` + `platform:`;
   `AdFlowNativeAd` sizes through a `_NativeSlot` render object (ADR-074's
   rules kept). Before/after checked on an Android emulator and the iPhone
   Duo simulator, folded and open; clicks still land. A second independent
   review (no blocker) added: no throw on an unsupported platform (Android
   geometry), tests for each relayout, IntrinsicHeight, dry layout and the
   facade's platform (each neuter-checked), corrected docs. 672 tests.
   Follow-up: the small template — done, item 8.

8. Small native template no longer cut off (ADR-090; built as 6.1.1 on
   `fix/native-small-template`, folded into the unreleased 6.1.0 on
   `release/6.1.0`). Measured with ADR-089's probe: Android's template is a quarter
   of its width (94.86 dp at 379.43 dp wide, 222.86 at 891.43; the old 90
   hid the call-to-action button and half the "Ad" badge at 891), iOS's
   104.33 pt at both 434 and 919 pt wide (90 squeezed it). Small is now
   `width / 4` on Android and 104.31 on iOS in `reservedHeightFor`.
   Before/after on a temporary Pixel 9 AVD (portrait, landscape) and a
   temporary iPhone Duo simulator (folded, open), both deleted afterwards;
   a tap on INSTALL still opens the store / reaches `onAdClicked`. Evidence
   (screenshots, uiautomator dumps) is in the side-session notes folder,
   `small-template/`, outside the repo. 11 new tests, neuter-checked (a
   fixed 90 fails 13 tests). Google's iOS small template has validator findings
   of its own that no slot height fixes — its image (a square a quarter of
   the width) overflows above ~417 pt and is under 120 pt below 480 — so
   the docs say to keep an iOS small slot at most 400 wide.

9. google_mobile_ads `^9.3.0` is the floor (ADR-091): plugin CHANGELOG,
   9.2.0↔9.3.0 source diff and Google's release notes read; no ad_flow API
   change; iOS SDK `~> 13.13` (apps may need `pod update`); Next-Gen builds
   now exclude `play-services-ads` app-wide. MIGRATION "6.0.x → 6.1.0".

Not done — issue part 2, the built-in `clickGuard`: a refusal with its own
reason needs a new `AdBlockReason` case, which is breaking (ADR-088
Rejected). Decided 2026-12-14: 7.0, with its own reason — issue #24; #21
closed as completed.

### Before that

**Phase 34 — 6.0.0, the simplification release (2026-11-18)** — **shipped and
published** (ADR-083…087). 5.5.0: PR #19 squash-merged as `8416e87`, tag
`v5.5.0`, on pub.dev. 6.0.0: PR #20 squash-merged as `51015be`, tag `v6.0.0`,
on pub.dev (latest). Both via the tag-triggered `publish.yml`, after main's own
CI on each merge commit was green (ci, pana, example-build, example-build-ios).

Done (one commit each, tree green after each):

1. Removed `forwardConsent` / `MediationConsentFailurePolicy` /
   `RequestConfigFailurePolicy` — startup is one pipeline again.
2. Removed runtime SSV (`setServerSideVerification`, the finalize hook).
3. Removed client-side banner refresh (`minRefresh`, `revision`) and
   `setBlockingViewAdVisible`.
4. `show()` completes when the ad closes → `AdShowResult`;
   `showAtLaunch(maxWait:)` waits for the launch ad; `triggerMode` →
   `showOnResume`; app-open preloads at startup.
5. `canShow` hint (`FrequencyCapPolicy.allowsNow`); nullable slot getters.
6. Test ads automatic in debug (`testMode` null = `kDebugMode`); IDs optional
   in test mode; `AdFlowConfig.test()` removed.
7. Policy collaborators moved to `ad_flow_testing.dart`.
8. Docs: README rewritten (845 → ~330 lines), CHANGELOG/MIGRATION 6.0.0,
   MEDIATION_SETUP, this file, CLAUDE.md, SKILL §0/§6, ADR-083; version 6.0.0.

9. CI on PR #19 broke when CI moved to Flutter 3.50 (`2011fad` on the 5.5.0
   branch, pushed): targeted ignores on the deprecated `material.dart`
   imports; the example's Android build now matches the 3.50 template
   (Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20). The v6 branch is rebased on top
   of it, and its example now builds locally too (`flutter build apk --debug`,
   2026-11-18). If a build fails at once with "Cannot lock execution history
   cache … already locked by this process", a Gradle daemon from an earlier
   aborted build holds the lock: `cd example/android && ./gradlew --stop`.

10. Independent review (fresh agent) before release: 3 should-fix issues and
    several nits, all fixed (ADR-083 addendum): presentation-only show
    timeout, expired-ad self-heal, `showAtLaunch` no-wait on Remove-Ads /
    dispose-safe, interface `canShow`, per-platform test-ID resolution,
    implementer notes, stale comments.

11. Documentation pass: every snippet in `doc/NATIVE_ADS_SETUP.md` and
    `doc/MEDIATION_SETUP.md` compiles against the 6.0 API, and README §7's
    test runs (with both imports — the snippet showed only the testing one
    until the final review, item 18). `dart doc --dry-run`: the only warning left is the
    README checklist's `[ ]` (GitHub task-list syntax, harmless). Fixed:
    2 unresolved references, `AdBlockReason.expired` (all full-screen formats,
    not only app open), `AppOpenAdController` (points at `showAtLaunch`),
    `AdFlowErrorKind.timeout`, `TestAdUnitIds` wording; `banner()`/`native()`
    and both widgets now document that a slot with no ID for the running
    platform throws `invalidConfig` (README, CHANGELOG and MIGRATION say so
    too); the library doc has a quick start. `pana --no-warning .`: 160/160.

12. Public surface cut (review F7, ADR-084): `ad_flow.dart` exports 71 types +
    4 helpers (was 100), everything else a test double needs is in
    `ad_flow_testing.dart`. Checked against the nine apps first — nothing they
    use moved. `test/architecture/public_api_test.dart` pins the list.

13. Docs reset (review Phase 4): `DECISIONS.md` is now an index of
    ADR-001…083 (full text in `archive/DECISIONS_v2-v6.md`) plus new records
    from ADR-084; the stale v2 files (MASTER_PROMPT, START_HERE, specs, old
    audits) moved to `archive/`. The review's plan now carries a status line
    per phase.

14. Placements without a slot render nothing (ADR-085, Faiz left the call to
    Claude): `AdFlowBanner(adFlow:)` / `AdFlowNativeAd(adFlow:)` collapse to
    `SizedBox.shrink()` where their slot has no config or no ID for the
    platform (debug prints why) instead of throwing in `initState`.

15. The consent primer is gone (ADR-086, Faiz left the call to Claude): with
    ATT after GDPR it made four privacy screens in a row for EU iOS users, and
    an App Store reviewer read it as asking twice. The ATT primer stays. The
    public API is 68 types + 4 helpers now.

16. Device check, iOS simulator (iPhone 18 Pro, iOS 27, debug, Google's
    sample units), all as designed:
    - first install: home at once, no launch ad (no earlier consent);
      outside the EU, UMP's IDFA message then Apple's prompt;
    - every format loads; the native validator reports no issues; paid
      events arrive; AdMob refreshes the banner server-side;
    - `show()` completes on the close (the SnackBar came ~12 s after the
      dispatch, longer than a SnackBar lives) and the next ad is preloaded
      at once; first interstitial tap → `userActionPacing` (2 actions);
      rewarded and RI grant the reward; RI intro first, skip →
      `introSkipped`; an RI 8 s after the rewarded closed →
      `frequencyCapped` (15 s global gap from the close, ADR-040);
    - app open on a warm return; a second return within 4 min →
      `frequencyCapped`; cold relaunch with consent stored → the launch ad
      over the loading screen, home after the close;
    - EU (debug geography): the GDPR form is the first screen, Apple's
      prompt only after the answer, no second tracking question; the
      privacy-settings button shows; Remove-Ads blocks every slot and
      removes the banner and the native card.
    Not covered: the client-driven `attExplainer` primer on a device —
    Google's sample app ID has a console IDFA message, so UMP asks itself
    and ad_flow (correctly) skips its own step; needs a real app ID without
    that message. Android not run on a device/emulator (the APK builds).
    Flutter 3.50 migrated the example's iOS target to 15.0 (Flutter ≥ 3.47
    needs iOS 15) — committed with the example.

17. Device check, Android emulator (Pixel 10 Pro, Android 17, profile build,
    Google's sample units): every format, `show()` completing on the close,
    action pacing, rewarded and RI rewards, RI intro first, app open on a warm
    return and the 4-min cap, the EU GDPR form first, privacy settings
    reopening the form, and a consent change dropping and reloading the ads —
    all as designed. The startup gate showed in the log (loads waited for the
    request configuration, then went out). One finding, fixed (ADR-087): a
    failed launch load no longer holds the loading screen for the rest of
    `maxWait`. The cold-start launch ad missed the 3 s wait on this emulator
    (ad ready at ~4 s); the default stays 3 s.

18. Final independent review of items 11–17 (8 commits): no correctness bug
    in the changed code. Fixed what it found:
    - a per-placement `config:` skipped validation and an ID-less slot got a
      sample ad in debug but an empty slot in release (ADR-085 addendum);
    - `public_api_test`'s parser could miss declaration forms (public
      extensions, generic or record-returning functions, nested exports) —
      now strict: every top-level line must be read or the test fails, with
      its own parser tests;
    - docs: README §7 / testing-library snippet needed both imports;
      `presentationTimeout` was named on a class apps cannot import;
      `expired` left out native; the launch-wait rationale was overstated;
    - older: disposing during the launch wait now ends it (ADR-087 addendum).

## Next (ordered)

1. The app that reported the click spike adds its guard on 5.6.0 (5 clicks in
   24 h → no full-screen ads for 3 days), then AdMob is read by app version.
2. Issue #24, the built-in `clickGuard` (#21's part 2), is for 7.0: its
   defaults (or whether it is needed) come from item 1's AdMob numbers.
3. Device check left: the client-driven `attExplainer` primer with a real
   app ID that has no console IDFA message (iOS item 16, Android item 17).
4. Apps still on `^5.x` get the ATT-order fix and the click hook with a
   `pub upgrade` to 5.6.0 (iOS may also need `pod update`); 6.0 needs the
   migration below.
5. Migrate the nine apps (one session per app, in its own repo), deleting their
   wrappers: wait-for-close adapters, `FullScreenPacing`, `PrivacyOptionsMirror`,
   nahjal's `ConsentThenAttGateway` + TCF channel, launch-wait code, debug
   placeholder IDs, and the `consentExplainer` argument (novels, jadval,
   nahjal_balagha, dehkhoda). The README's "Set up with AI" prompt is written for this.

## How to verify

`dart format --output=none --set-exit-if-changed .` && `flutter analyze` &&
`flutter test` (≈683 tests) && `cd example && flutter analyze && flutter test`
&& `dart pub publish --dry-run`.

## Traps hit this phase

- The iPhone Duo simulator has two screens: `xcrun simctl io <udid>
  screenshot` fails with "Invalid argument" until you pass `--display=1`
  (folded, the outer screen) or `--display=3` (open); `simctl io <udid>
  enumerate` lists them. Those are raw 3x pixels — measure there, not in the
  panel's scaled screenshots. The panel itself needs the user's grant; an
  unanswered request blocks the device for ten minutes.
- `adb shell settings put system user_rotation 1` did not survive an app
  relaunch on the API 37.1 emulator; `adb shell wm user-rotation lock 0|1`
  does.

- The maintainer's Android emulator has ~700 MB free: the 155 MB debug APK
  fails with `INSTALL_FAILED_INSUFFICIENT_STORAGE`. Use
  `flutter build apk --profile --target-platform android-arm64` (~31 MB; the
  example's IDs are Google's sample units, so profile mode still serves test
  ads), and uninstall the example afterwards. By 2026-12-13 its
  `Pixel_10_Pro` AVD had 444 MB free and refused even the 32 MB profile APK
  ("Requested internal only, but not enough space"): create a temporary AVD
  (`avdmanager create avd -n and-xxxx -k "system-images;android-37.1;google_apis_playstore_ps16k;arm64-v8a" -d pixel_9`,
  10 GB data partition), test there, and delete it afterwards.

- Google's sample app ID has a console IDFA message, so on a device UMP asks
  ATT itself and the client-driven `attExplainer` step is (correctly)
  skipped — that path cannot be exercised with sample IDs.
- In test mode Google's native ad validator pops up again after every
  full-screen ad: Google's overlay, not ours.

- Since 6.0 `show()` completes on the CLOSE: a test that `await`s a successful
  show before simulating the dismissal hangs. Use `dispatch()` from
  `test/support/show.dart` to assert the dispatch decision, or start the show,
  pump, simulate the close, then await.
- `kDebugMode` is true under `flutter test`, so a config without `testMode`
  resolves Google's sample IDs in tests; tests that assert configured IDs set
  `testMode: false`.
