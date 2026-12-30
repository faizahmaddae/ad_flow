# DECISIONS — ad_flow

Architecture decision records. **ADR-001 … ADR-083** (v2 → 6.0, July →
November 2026) are archived in full in
[archive/DECISIONS_v2-v6.md](archive/DECISIONS_v2-v6.md). The index below has
their titles; when code or docs cite one (`ADR-028`), grep the archive for the
number. Settled decisions are not relitigated without new evidence (a real
app, a device log, the plugin's source).

New records go at the end of this file, numbered from ADR-084, each a few
lines: **Context** → **Decision** → **Rejected** → **Consequences**.

## Index — ADR-001 … ADR-083 (archived)

"→ revised by" marks a record a later one changed in part or in full —
read both.

- ADR-001 — Ground-up rewrite to v2 · accepted
- ADR-002 — Clean v2 public API + MIGRATION.md · accepted
- ADR-003 — Target `google_mobile_ads: ^9.0.0` · accepted
- ADR-004 — Dependency injection over global singletons · accepted
- ADR-005 — One reactive primitive: ChangeNotifier / ValueListenable · accepted
- ADR-006 — The SDK seam is the only door to google_mobile_ads · accepted
- ADR-007 — Foreground detection via AppStateEventNotifier · accepted
- ADR-008 — Exponential backoff + jitter for retries · accepted
- ADR-009 — FrequencyCapPolicy: per-format + global caps · accepted
- ADR-010 — Next-Gen SDK: opt-in, Android-only, default OFF · accepted
- ADR-011 — Manual preloading (no Flutter preload API) · accepted
- ADR-012 — Test ads only in code; production IDs via config · accepted
- ADR-013 — Add rewarded interstitial with mandatory intro/skip · accepted
- ADR-014 — Publish as 2.0.0 · accepted
- ADR-015 — v1 parked under `legacy/v1/`, excluded from analysis and publish · accepted
- ADR-016 — Seam refinements: UMP primitives live in AdSdk; view handles build their own widget · accepted
- ADR-017 — Hand-written immutables; no freezed/build_runner (resolves ADR-P1) · accepted
- ADR-018 — No `appId` field in AdFlowConfig · accepted
- ADR-019 — ATT handled by UMP; no `app_tracking_transparency` dependency · accepted
- ADR-020 — Consent flow degrades to `canRequestAds()` on failure, surfacing `lastError` · accepted
- ADR-021 — Interstitial user-action pacing activates on first `recordUserAction()` · accepted
- ADR-022 — Public surface: zero google_mobile_ads re-exports; FakeAdSdk ships via `ad_flow_testing.dart` (resolves ADR-P3) · accepted
- ADR-023 — Rewarded interstitial intro presenter is injected at `AdFlow.initialize` · accepted
- ADR-024 — Concurrency-safety pass: synchronous re-entry guards close three real races · accepted
- ADR-025 — Sequential invariant self-review (1,2,5,6,8,9) closes Phase 14, finds and fixes a real staleness bug · accepted
- ADR-026 — Independent code review (Opus, commit `3ede24d`): 1 blocker + 3 majors + 4 minors + 2 test-hardening items + nits, all fixed · accepted
- ADR-027 — `AdFlow._start()` bounds `sdk.initialize()` with a 30s timeout (example-app hang triage) · accepted → revised by ADR-028
- ADR-028 — the example-app freeze was ours after all: `updateRequestConfiguration` must run AFTER `initialize()`, never concurrently · accepted
- ADR-029 — never build banner/native controllers inside `build()`; harden the widgets against a controller swap · accepted
- ADR-030 — client-driven ATT + presenter-based consent/ATT explainers (restores v1's `initializeWithExplainer`) · accepted (amends ADR-019)
- ADR-031 — ATT denial must never suppress a REQUIRED GDPR form (compliance fix + rename) · accepted (corrects ADR-030)
- ADR-032 — non-blocking `AdFlow.initialize()`: return immediately, run startup in the background · accepted
- ADR-033 — config-before-load gate: no ad request before `updateRequestConfiguration`, even for on-demand first-frame loads (closes an ADR-032 regression) · accepted → revised by ADR-061
- ADR-034 — errors DEGRADE, never wedge: every boundary catches `Object`, not just `AdFlowError` · accepted
- ADR-035 — the consent flow is RETRIED, and the gate WAITS for it (weak-network revenue) · accepted (amends ADR-032/033)
- ADR-036 — adaptive banners follow the layout width (reload on rotation/fold) · accepted
- ADR-037 — a broken device clock must not permanently block every ad · accepted
- ADR-038 — package-supplied screens must scroll, because their dismiss control is mandatory · accepted
- ADR-039 — the GLOBAL frequency cap gates INVOLUNTARY ads only · accepted
- ADR-040 — the frequency gap runs from the previous ad's DISMISS, not its SHOW · accepted
- ADR-041 — client-side banner refresh OFF by default; a refresh never blanks the slot · accepted → revised by ADR-083
- ADR-042 — an app-open ad never stacks on a banner/native ad · accepted → revised by ADR-083
- ADR-043 — app-open shows on the FIRST genuine warm return · accepted
- ADR-044 — `AdFlow.initialize()` is idempotent · accepted
- ADR-045 — `AdBlockReason`: a diagnostic surface, NOT a new `AdLoadState` case · accepted
- ADR-046 — banner refresh/resize interleavings: defer, re-validate, reconcile · accepted
- ADR-047 — a handle swap must REMOUNT the plugin's AdWidget (ObjectKey per handle) · accepted
- ADR-048 — seam hardening: refresh survival, dispatch normalization, reactive dimensions · accepted
- ADR-049 — show() uses cheap live checks; the click latch gets a close-grace window · accepted
- ADR-050 — live ads come DOWN when no longer permitted (registry + recheckGate) · accepted
- ADR-051 — full-screen preloads expire: shared maxAdAge with proactive replacement · accepted
- ADR-052 — runtime SSV updates; observability (paid-event slot + AdResponseSummary) · accepted
- ADR-053 — fail-fast config validation; null-safe slot getters; primer first-frame wait · accepted
- ADR-054 — seeded random-interleaving fuzz as a permanent regression net · accepted
- ADR-055 — 3.0.0: the compat-forbidden cleanup, and the redesigns deliberately rejected · accepted
- ADR-056 — nothing throws its way into a wedge: gate containment + app-callback isolation · accepted
- ADR-057 — per-load watchdog (RetryConfig.loadTimeout) · accepted
- ADR-058 — SSV is fail-closed at load · accepted
- ADR-059 — rewarded-interstitial show is an atomic reservation; RI joins the global cap · accepted (revises ADR-039 for RI)
- ADR-060 — frequency caps are memory-authoritative; persistence is serialized write-behind · accepted
- ADR-061 — request configuration is a retried process with an explicit failure policy · accepted → revised by ADR-083
- ADR-062 — honest mediation surfaces; no "UMP handles it all" claim · accepted
- ADR-063 — 4.1.0 post-release audit: no silent failure, take two · accepted
- ADR-064 — consent forwarding + deferral fail CLOSED by default (5.0.0 release gate) · accepted (corrects ADR-063's degrade-open forwarding) → revised by ADR-065
- ADR-065 — remove deferMediationInit; forward consent BEFORE initialize; serialize the forwarder source; invalidate stale-consent ads (release gate) · accepted → revised by ADR-066, ADR-083
- ADR-066 — simplification pass: fold stale-consent invalidation into `recheckGate`; rename `failOpen → unsafeFailOpen` (5.0.0, post-redesign) · accepted → revised by ADR-083
- ADR-067 — App Open trigger modes + explicit one-shot cold-launch opportunity (5.1.0) · accepted → revised by ADR-083
- ADR-068 — runtime SSV: finalize the loaded handle BEFORE publishing AdLoaded; generation-serialize updates (5.1.0) · accepted (hardens ADR-058 / the 4.1 runtime-SSV mixin) → revised by ADR-083
- ADR-069 — native ads expire (~55 min) and reload through the normal gate (5.1.0) · accepted (generalizes ADR-051 to native)
- ADR-070 — Remove-Ads collapses view ads to zero; deterministic adaptive pre-load placeholder (5.1.1) · accepted (corrects the ADR-050 kill-switch layout + the review-finding-#8 placeholder estimate)
- ADR-071 — never load while Mobile Ads init is in flight (incl. the forwardConsent path); close the disableAds() in-flight-load race; operationally-correct SSV docs (5.2.0) · accepted (hardens ADR-032/033/061 init-settle; extends ADR-050 kill-switch)
- ADR-072 — cached-consent startup fast path; final full-screen dispatch guard (5.2.1) · accepted (extends ADR-035 consent-as-a-process; extends ADR-024/050/071 same-turn revocation)
- ADR-073 — anchored adaptive banners are sized from the PLATFORM's post-load size; per-format sample ad units; opt-in opaque slot background (5.3.0) · accepted (corrects ADR-003's premise; completes the loaded-state half ADR-070 left open)
- ADR-074 — a native ad holds ONE box in every state: the full width it is given, at the reserved height (5.3.1) · accepted (completes ADR-070's native half; the native counterpart of ADR-073's width handling)
- ADR-075 — an ad the show engine will not show is dropped in the same turn as the claim release, never rolled back to `AdLoaded` first (5.3.1) · accepted (closes an ADR-024-class double load in ADR-072's final guard)
- ADR-076 — a closed gate is re-checked at most once a second, whatever `RetryConfig` says (5.3.1) · accepted (closes the config-induced case the ADR-035 addendum left open; ADR-053's validation unchanged)
- ADR-077 — a load that keeps failing re-arms at most once a second, whatever `RetryConfig.cooldown` says (5.3.1) · accepted (closes the failure-path case ADR-076 left open; ADR-053's validation unchanged)
- ADR-078 — `google_mobile_ads: ^9.2.0` is the floor; anchored banners are now Google's LARGE format for real (5.4.0) · accepted (amends ADR-003; closes the upstream half of ADR-073) → revised by ADR-081
- ADR-079 — an anchored banner reserves the height earlier banners of its width rendered at (5.4.0) · accepted (amends ADR-070's anchored placeholder; follows ADR-078)
- ADR-080 — integration boilerplate becomes one argument: `Screen.presenter(navigatorKey)` and `AdFlowBanner(safeArea:)` (5.4.0) · accepted (additive; keeps ADR-023/030's presenter pattern and ADR-070's zero footprint)
- ADR-081 — an opt-in classic anchored size: `BannerConfig.anchoredSize` (5.4.0) · accepted
- ADR-082 — the GDPR flow first, Apple's tracking question last; none after a purpose-1 refusal (5.5.0) · accepted (corrects ADR-030's ATT-first order; keeps ADR-031)
- ADR-083 — 6.0.0: the public surface follows what the apps do; unused machinery goes · accepted

## ADR-084 — The main library exports only what app code uses · accepted (2026-11-18)

**Context.** The 2026-11 review (F7) counted 105 exported types at 5.4,
internals included — the whole seam, the policy collaborators — so every
internal fix risked a major (2.0 → 5.0 in six days). ADR-083 moved the policy
collaborators out; 100 remained. The nine apps' `lib/` and `test/` use none of
the seam's handles, events or load specs, `FullScreenAdControllerBase`,
`BannerHeightMemory`, `SharedPrefsKeyValueStore` or `toRequestConfig()`;
`InMemoryKeyValueStore` only in tests that already import
`ad_flow_testing.dart`. `AdSdk`, `KeyValueStore`, `AdPlatform`,
`currentAdPlatform` and `asAdFlowError` do appear in app `lib/` code.

**Decision.** `package:ad_flow/ad_flow.dart` exports 71 types and 4 helpers:
the seam as `show AdSdk` (the `sdk:` injection type), `ad_sdk_types.dart`
through an explicit show-list (a new seam type is internal by default),
`key_value_store.dart` as `show KeyValueStore`. `ad_flow_testing.dart` adds
everything a test double needs (seam types, the full-screen engine,
`BannerHeightMemory`, `InMemoryKeyValueStore`, the policy collaborators).
`AdFlowConfig.toRequestConfig()` became the hidden top-level
`requestConfigFrom()`. `test/architecture/public_api_test.dart` pins the
75 names.

**Rejected.** The review's "~30 types": the apps really use the `AdLoadState`
family, the consent types, the controller classes and `AdPaidEvent`; hiding
them would break nine apps for nothing. `@internal` (package:meta) on the
controllers' `handle` getters — a new dependency for a marker the testing
library already gives. Moving `AdSdk` as well — app services take
`AdSdk? sdk` in `lib/`, and importing the testing library from app code would
be worse.

**Consequences.** Part of the 6.0.0 break (CHANGELOG, MIGRATION). An addition
to the main library needs an app that uses it; otherwise it goes in
`ad_flow_testing.dart`. That library is still public (app tests use
`FakeAdSdk`), so semver applies to it too. `BannerAdController.handle` /
`NativeAdController.handle` still return seam types (the widgets need them);
no app uses them.

## ADR-085 — A placement whose slot is not configured renders nothing · accepted (2026-11-18)

**Context.** Since 6.0 a slot may exist on one platform only: its full-screen
getter is null elsewhere. `AdFlowBanner(adFlow:)` / `AdFlowNativeAd(adFlow:)`
instead called `ads.banner()` / `ads.native()` in `initState`, which throw
`AdFlowError(invalidConfig)` without a config or an ID for the platform — a red
screen in debug and a grey error box in release, in front of users. Faiz left
the call to Claude.

**Decision.** In `adFlow` mode both widgets mint through
`mintPlacement()` (`lib/src/widgets/placement_mint.dart`): an
`invalidConfig` error means "no slot here", the widget renders
`SizedBox.shrink()` (safe-area inset included) and a debug build
`debugPrint`s the reason once per mount. A later config that has an ID
mounts and loads; losing it drops the owned controller. The controller
factories still throw — a direct call is a programming error.
Guarded by `test/widgets/unconfigured_placement_test.dart` (4, neuter-checked).

**Rejected.** `FlutterError.reportError` for the missing ID: it fails app
widget tests and floods crash reporting for an intentional one-platform slot.
A nullable `banner()` / `native()`: the `…OrNull` shape ADR-083 removed, and
the widget path is the recommended one. Asserting in debug: debug and release
would differ again (ADR-083 addendum).

**Consequences.** A forgotten ID shows as an empty slot plus one debug log
line, not a crash. Other `AdFlowError`s still propagate.

**Addendum (final review, 2026-11-18).** A per-placement `config:` skipped
the checks `initialize()` gives the global one, and the ID-less placeholder
resolved under the automatic debug default: `PlatformAdUnitId()` showed a
sample ad in debug and — with this ADR swallowing the release error — an
empty slot in release, silently. Now `banner()` / `native()` run
`validateBannerConfig` / `validateNativeConfig` (shared with
`AdFlowConfig.validate`) on a per-placement config, and `resolveAdUnitId`
treats an ID-less slot as a placeholder only with an explicit
`testMode: true`. Debug and release agree again. Guarded in
`unconfigured_placement_test.dart` and `ad_flow_config_test.dart`
(neuter-checked).

## ADR-086 — No primer before the GDPR form · accepted (2026-11-18)

**Context.** Review open decision 4. Since ADR-082 the order is GDPR first,
ATT last, so an EU user on iOS with both primers met four privacy screens in
a row: consent primer → UMP form → ATT primer → Apple's prompt. dehkhoda's App
Store reviewer read primer + prompts as asking twice. The default primer copy
also asked for consent before the form did ("we'd like your consent on the next
screen"), which a regulator can read as nudging. Four apps pass
`consentExplainer` (novels, jadval, nahjal_balagha, dehkhoda). Faiz left the
call to Claude.

**Decision.** The consent primer goes: `consentExplainer`,
`consentExplainerContent`, `ConsentExplainerScreen`, `ConsentExplainerContent`,
`ConsentExplainerPresenter`, and the gateway's primer step. The UMP form is
the first thing the user sees; the app's wording belongs in the message
itself (Privacy & messaging). The ATT primer stays: Apple allows a screen
that explains the prompt, and it now runs after the GDPR flow. The seam keeps
`getConsentStatus()` / `isConsentFormAvailable()` (UMP primitives a custom
gateway may use). The public API drops to 68 types + 4 helpers (ADR-084's
pin updated).

**Rejected.** Keeping it opt-in: every app that used it got the four-screen
start, and its removal costs each of them one argument in a migration they
make anyway.

**Consequences.** Breaking (6.0.0; CHANGELOG, MIGRATION). The ordering test in
`consent_gateway_test.dart` now also asserts that nothing of the app runs
before the form.

## ADR-087 — `showAtLaunch` stops waiting when the load fails · accepted (2026-11-18)

**Context.** The Android device check (emulator, profile build): the wait
for the launch ad ended only on ready, a definite refusal, or `maxWait`. A
first load that FAILED (offline, no fill) kept the loading screen up for the
rest of `maxWait`, waiting on a request that had already failed (with the
default retry timing no retry lands inside 3 s). The same check measured a cold start
where the SDK finished initializing at ~2.2 s and the ad was ready at ~4 s,
so a 3 s `maxWait` missed it there (iOS simulator: shown within 3 s).

**Decision.** `_waitUntilReady` also completes on `AdFailed`, including a
failure that happened before `showAtLaunch` was called; the refused show then
returns `blocked(notReady)` and kicks off the next load for a warm return.
The default `maxWait` stays 3 s (ADR-083): the README now says a slow device
may need a longer one when the loading screen stays up anyway.

**Rejected.** Raising the default to 5 s on one emulator run: an emulator
starts the Google SDK slower than a phone, and the cost — a longer loading
screen on every cold launch where the ad is slow — lands on every app.

**Consequences.** Offline or no-fill launches enter the app as soon as the
load fails. Guarded by `app_open_launch_test.dart` ("a load that FAILS …",
neuter-checked).

**Addendum (final review, 2026-11-18).** With a long `maxWait` and a fast
retry an ad could still have arrived inside the window; entering the app on
the first failure is the deliberate choice, and the docs now say so instead
of claiming no ad could come. Disposing the manager now also ends a pending
wait (it used to run until `maxWait`) — "disposed WHILE waiting" in the same
suite, neuter-checked.

## ADR-088 — Ad clicks reach the app: `AdFlow.onAdClicked` · accepted (2026-12-12)

**Context.** Issue #21. The seam maps the SDK's click callback to
`AdClickedEvent` (full-screen) and `ViewAdEvent.clicked` (banner/native), but
the full-screen engine dropped it and the view controllers used it only for
the ADR-042 latch. ad_flow owns every SDK callback, so an app could not see a
click at all; the app-lifecycle route does not work either (on Android the app
is already in the background under the ad's activity). An app on ad_flow saw
AdMob report 4 interstitial impressions with 36 clicks, then 3 with 81, then 3
with 192: one device, growing daily — invalid traffic that Google filters and
holds the publisher responsible for, with the private invalid-clicks form
retired. The usual protection is a client-side click guard, and it needs a
click signal. Plugin source (9.3.0) checked: every format's click reaches Dart
through `_invokeOnAdClicked` — Android `FlutterFullScreenContentCallback` and
`FlutterAdListener.onAdClicked` (banners inherit it; the class comment saying
otherwise is stale), iOS `adDidRecordClick`, `bannerViewDidRecordClick`,
`nativeAdDidRecordClick`.

**Decision.** `AdFlow.onAdClicked` (`void Function(AdClickEvent)`), shaped like
`onPaidEvent`: assignable at any time and read at click time; each controller
dispatches through `guardedCallback`, so a sync throw or an async rejection is
reported and changes nothing. `AdClickEvent` is a value in `core/` (it is not a
seam type): `slot` (the format: the controllers' `slotName`s, as in
`AdPaidEvent.slot`), `adUnitId`, `isFullScreen`, and `adSourceName` read from
the clicked ad's response (a read that throws costs only the source). All six
formats report; for banner/native only `clicked` does (`opened` still feeds
the ADR-042 latch, as before). Exported from the main library, the 69th type:
app code uses it.

**Rejected.**
- A positional hook like `onAdBlocked(slot, reason)`: a class can gain a field
  in a minor release, a function signature cannot.
- An `AdFormat` enum: a new enum case is a breaking change (SKILL §6), and the
  other surfaces tag with the slot string.
- Full-screen clicks only (the issue's minimum): banner and native clicks are
  invalid traffic too, the seam already had them, and one hook for every
  format is what `onPaidEvent` does.
- The built-in guard in this release (issue part 2, `AdFlowConfig.clickGuard`).
  Refusing a show with a *distinct* reason needs a new `AdBlockReason` case,
  which is breaking, and an app already has every lever: `onAdClicked`, its own
  check before `show()`, and `ads.appOpen?.stop()` / `start()` for resume ads.
  Left for the maintainer: 7.0 with its own reason, or now with
  `frequencyCapped` as the reason. **Decided 2026-12-14: 7.0, with its own
  reason** (issue #24), after the app-side guard's AdMob numbers; #21 closed.

**Consequences.** Additive: 6.1.0, and 5.6.0 on the 5.x line for the nine
apps still on `^5.x` (the issue suggested 5.4.0, which is taken). README §6
describes the guard. Guarded by `test/facade/click_hook_test.dart` (all four
full-screen formats, banner and native; without any click dispatch 11 of
its 13 tests fail), the isolation tests in `error_containment_test.dart` and
`async_callback_containment_test.dart`, `ad_click_event_test.dart`, and a
click-count invariant in the interstitial fuzz (without the dispatch, 17 of 24
seeds fail).

**Addendum (independent review + device check, 2026-12-12).** No blocker in
the click path. Changed after the review:
- **Repeat clicks verified on iOS and Android** (Google's test ads, plugin
  9.3.0): on the iOS simulator (SDK 13.13.0), two clicks on one interstitial
  and two on one banner each reached `onAdClicked`, with one paid event per
  impression, and `show()` still completed on the close. On an Android
  emulator (API 37.1, 2026-12-13) the same held, plus one native click, with
  both the 6.1.0 and the 5.6.0 example; on each return from the browser while
  the interstitial was up, the App Open ad stayed blocked (`otherAdShowing`).
- **`AdClickEvent` is a `final class`** (apps construct it in tests but never
  implement it, so a field can be added in a minor) and gained `responseId`
  (the same ID means the same ad — a guard can tell many clicks on one ad from
  one click on many).
- **Guard advice completed** (README, dartdoc): `stop()` covers only resume
  ads — a guard also skips `showAtLaunch()`, or uses `disableAds()`, which
  stops every load and show; both, like the hook, belong to one `AdFlow` and
  are re-applied after every `initialize`.
- **`guardedCallback` used `catchError`, whose handler must return the
  Future's type**: a callback returning a failing `Future<bool>` (a
  `prefs.setStringList` in the hook, which the guard advice invites) raised a
  second, uncaught `ArgumentError`. Now `then<void>(…, onError:)`; fail-first
  test in `callback_guard_test.dart` and through the real chain in
  `async_callback_containment_test.dart`.
- More tests: attribution across two consecutive ads, a throwing hook on a
  native ad, an async rejection on a banner click, and a click-count invariant
  in the banner fuzz (without the dispatch, 9 of 24 seeds fail; on 5.x it
  also covers the client-side refresh swap).
- Kept: a click the SDK reports after ad_flow let go of the ad (closed,
  replaced, disposed) is dropped — the plugin drops events for disposed ads
  too, and it can never be credited to the wrong ad.

**Addendum (second check before release, 2026-12-13).** Android verified (above).
A second independent review found no blocker. Changed:
- **`enableAds()` is decided in one place** (README): the guard advice named
  only Remove-Ads, but any caller of `enableAds()` ends a guard's
  `disableAds()` cooldown — a remote kill switch that turns ads back on
  whenever its flag is off (the 5.x README's own example, fixed there) would
  lift it on the next config fetch, and a Remove-Ads purchase with it.
- **`safeUnawaited` had the same `catchError` bug** (latent: every caller
  passes a `Future<void>`); now `then<void>(…, onError:)`, fail-first test.
- Tests: a click after the dismiss or after dispose is not reported (fails
  if the subscription outlives the ad); the native click carries its
  response (fails without the read). A `reported` check that could never
  fail is gone: the old second error was an uncaught zone error, which
  fails the test by itself.

## ADR-089 — A native slot is as tall as Google's template at its width · accepted (2026-12-13)

**Context.** `AdFlowNativeAd` reserved a fixed 320 for the medium template
(RESEARCH: "medium ≈ min 320×320"). The 6.1.0 release check's Android
emulator run (API 37.1, Pixel 9 profile) showed the example's medium
template with its call-to-action button cut to 26 px, about 10 dp. Google's
Android template (`gnt_medium_template_view.xml`) is a `NativeAdView` fixed
at 350 dp: a 190 dp media view, a 60 dp headline row, the body and a
35–50 dp button. A 320 slot clipped its bottom 30 dp. The iOS template
(`GADTMediumTemplateView.xib`) sizes itself and is pinned to the top of the
slot: a 16:9 media view of the full width, then a 51 pt headline row, the
body or star-rating label, a 39 pt button and three 10 pt gaps. A slot a
little short drops the body's last lines (the label gives way first:
compression resistance 750); below `width × 9/16 + 140.33` required
constraints break: at 903 pt wide in the 320 slot the button covered the
headline row. Google's native validator reported no issue either way. Measured with
a 640-tall probe slot: Android 350.1 dp at 379 dp wide; iOS 384.5 pt at
434 pt wide with a one-line label (434 × 9/16 + 120 + 20.3).

**Decision.** `NativeAdController.reservedHeightFor(width)`. Medium is 350
on Android and `width × 9/16 + 181` on iOS. The 181 is the 120 pt column
(51 + three 10 pt gaps + 39) plus three lines of 17 pt body text, 20.33 pt
each: an AdMob body is at most 90 characters, three lines at phone widths. Small stays 90 and factory rendering 100.
`reservedHeight` is `reservedHeightFor(320)`. `AdFlowNativeAd` sizes its
slot with it through a small render object (`_NativeSlot`). The slot keeps
ADR-074's rules: the full width it is given, the same box loading or
loaded, and the least width under an unbounded one; IntrinsicWidth (an
AlertDialog) still works. It also reports its intrinsic height for a width
(IntrinsicHeight, a stretched Row) and its dry layout. The platform comes
from the facade (`AdFlow.initialize(platform:)`), defaulting to the running
one; a platform ad_flow does not serve gets Android's geometry, never a
throw during layout.

**Rejected.**
- A LayoutBuilder: it throws under IntrinsicWidth (ADR-074).
- One constant per platform: iOS needs the width.
- Capping the width at 400 like Google's Flutter sample: it changes every
  wide layout and still needs a width-dependent height below the cap.
- Reserving one or two body lines on iOS: the template would not break (the
  body label gives way first), but a long body would lose its last lines in
  most phone slots. 181 shows the longest AdMob body in full at phone widths
  for at most 41 pt of blank space under a short one.

**Consequences.** A medium slot is taller than before: 350 on Android, and
361–406 on iOS phones (320–400 wide). On iOS it grows with the width — about
660 on a landscape iPhone, about 955 on a 13" iPad — because the template
does; an app that wants it smaller gives the slot a narrower width
(`ConstrainedBox(maxWidth: 400)`). On iOS an ad with a star rating or a
short body leaves up to 41 pt below its button, and a body longer than
three lines (four in a 250 pt dialog; taller scripts such as Thai or Hindi)
loses its last lines — cosmetic, not broken. Apps that set
`placeholderHeight` keep their height. Clicks still reach the ad through
the new box (checked on both platforms). Not re-measured: the small
template (90). Google's Android small template is width ÷ 4 tall
(`layout_constraintDimensionRatio="H,4:1"`), 90 only at 360 dp, and the
iOS one adds up to about 101 pt, so it likely has the same bug above
360 dp — a follow-up, measured the same way.

Guarded by `native_ad_controller_test.dart` (heights per kind and platform)
and `ad_flow_native_ad_test.dart`. The widget tests cover the slot at 343
and 600 wide on both platforms, loading and loaded, plus a width change
without a reload, IntrinsicWidth, IntrinsicHeight, dry layout, an unbounded
width, a controller swap, a `placeholderHeight` change, the facade's
platform and an unsupported platform. Neuter-checked: back to a fixed 320,
15 tests fail; a slot that ignores its width, 4–5; each of the relayouts,
the intrinsic heights, the dry layout, the facade wiring and the platform
fallback, its own test (second independent review, 2026-12-13).
The small template was measured too: ADR-090.

## ADR-090 — The small native template's slot: a quarter of the width on Android, 104.3 on iOS · accepted (2026-12-13)

**Context.** ADR-089 measured the medium template and left the small one's
90 unchecked. Google's sources disagreed with it: Android's
`gnt_small_template_view.xml` sizes its content with
`layout_constraintDimensionRatio="H,4:1"`, and iOS's
`GADTSmallTemplateView.xib` adds up its own height. Measured with ADR-089's
probe — a slot 300 tall over magenta next to the default slot over cyan
(google_mobile_ads 9.3.0, Google's sample units):
- Android (a temporary Pixel 9 AVD, API 37.1; uiautomator bounds): the
  template's box is 94.86 dp at 379.43 dp wide and 222.86 dp at 891.43
  (landscape): a quarter of the width both times. Its `NativeAdView` fills
  the slot and the box sits at its top. The 90 slot cut 4.9 dp of padding
  off its bottom at 379 dp; at 891 dp it hid the call-to-action button and
  half of the "Ad" badge.
- iOS (a temporary iPhone Duo simulator, iOS 27.2; raw 3x screenshots,
  `simctl io screenshot --display=1|3`): 313 px, 104.33 pt, at both 434 pt
  (folded) and 919 pt (open). The template is pinned to the slot's top
  (bottom ≥, ADR-089): 10 + the text column (a 15 pt bold headline, 18 pt
  tall, + 5 + the 19 pt Ad-badge row) + 10 + the button (the column ÷ 1.3,
  required) + 10 = 104.31. The 90 slot squeezed it to 90: a shorter button,
  tighter margins, its image cut at the top and bottom.

**Decision.** `reservedHeightFor(width)` gives the small template
`width / 4` on Android (0 under an unbounded width, where the slot is 0
wide) and 104.31 on iOS at any width. `reservedHeight` (at 320) becomes 80
on Android and 104.31 on iOS; factory rendering keeps 100. Nothing else
changes: `_NativeSlot` already sizes the slot from its width (ADR-089).
Shipped in 6.1.0, with ADR-089 (it was built as 6.1.1, then folded into
the unreleased 6.1.0).

**Rejected.**
- Keeping 90 as a floor on Android: below 360 dp the template is shorter
  than 90 (80 at 320), so a floor only adds blank space under it.
- Reserving for taller scripts on iOS: a Thai or Hindi headline makes the
  line taller (about 109 / 113 pt by ADR-089's line heights), so every Latin
  ad would get up to 9 pt of blank space, and a taller headline is only
  squeezed by a few points (a slightly shorter button), not cut.
- Rounding the iOS height up to a whole pixel (104⅓): the Flutter box and
  the platform view round differently per screen scale; the difference is
  under one pixel (a 1 px hairline of the slot's background can show under
  the template).
- Fixing Google's iOS image overflow (below) with the slot: the template's
  height does not follow the slot, so no slot height changes it.

**Consequences.** An Android small slot follows its width: shorter than
before under 360 dp (80 at 320), taller above it (100 at 400, 150 at 600,
223 at 891). An iOS small slot is 14 pt taller than before. Measured after
the fix: the whole template shows in both orientations on Android and on
both Duo screens; a tap on INSTALL opened the Play Store (Android) and
reached `onAdClicked` (iOS). Google's iOS template has limits of its own
that no slot height fixes: its image is a square `≤ 0.25 × width`, centred,
so above about 417 pt wide it is taller than the template and is cut, and
Google's validator reports "Advertiser assets outside native ad view" (the
SDK logs "Not all asset views lie inside the native ad view"); below 480 pt
it is smaller than 120 pt, so a video ad gets the validator's "MediaView is
too small for video" warning. At 400 wide only that warning remained, so
the docs say to keep an iOS small slot at most 400 wide. Android's validator
reported no issues at either width. Before/after screenshots and the
uiautomator dumps are in the side-session notes folder (outside the repo).

Guarded by `native_ad_controller_test.dart` (the small template per
platform at the measured widths) and `ad_flow_native_ad_test.dart` (the
slot at 343 and 600 wide on both platforms, loading and loaded; an Android
width change without a reload; IntrinsicWidth; IntrinsicHeight; an
unbounded width; the facade's platform). Neuter-checked: back to a fixed
90, 13 tests fail; Android ignoring the width, 7; the platforms swapped,
13; a wrong iOS height, 6.

## ADR-091 — google_mobile_ads `^9.3.0` is the floor · accepted (2026-12-13)

**Context.** google_mobile_ads 9.3.0 was published on 2026-12-09, and ad_flow
required `^9.2.0`. CI and apps already resolve 9.3.0, because nothing locks
the plugin. Read from its CHANGELOG, from a diff of the 9.2.0 and 9.3.0
sources in the pub cache, and from Google's release notes:
- iOS: the SDK goes from 13.11 to 13.13. 13.12 adds paid-event delegate
  callbacks and deprecates `paidEventHandler` and `adWillDismiss…`; 13.13
  adds `creativeSummary` and deprecates the old mediation adapter
  protocols. Nothing is removed or breaking.
- Android: the default SDK stays 25.5.0. The Next-Gen SDK goes from 1.5.0
  to 1.7.0, with fixes for banner load failures, the adaptive banner size
  and `onAppEvent`.
- UMP is unchanged.
- Dart: `AdError` gains `mediationError`, set only on Next-Gen show
  failures on Android.
- Gradle: a legacy build excludes the Next-Gen SDK from the whole app, and
  a Next-Gen build excludes `play-services-ads(-lite)`. The
  `USE_NEXT_GEN_SDK` define is now parsed as a boolean; in 9.2.0, `false`
  turned Next-Gen on.

ad_flow uses no new API. Its seam compiles and its 600+ tests pass on 9.3.0.
The example's `Podfile.lock` already moved to 13.13 for the 6.1.0 release
(ADR-088 addendum).

**Decision.** Raise the floor to `^9.3.0` in 6.1.0, and in 5.6.0 on the 5.x
line. Every app then gets the iOS SDK fixes and the define fix, and pana's
floor check tests the version CI actually builds. `mediationError` is not
surfaced: ad_flow targets the default SDK, where it is always null.

**Rejected.** Keeping `^9.2.0`. It costs nothing at resolve time, but it
lets an app's lockfile stay on 9.2.0 with the 13.11 iOS SDK, a combination
CI no longer builds.

**Consequences.** An app whose `ios/Podfile.lock` pins an older SDK runs
`pod update Google-Mobile-Ads-SDK google_mobile_ads` (MIGRATION, CHANGELOG).
Current `gma_mediation_*` adapters need `^9.1.0`, so they still resolve
(checked 2026-12-13). A Next-Gen build drops `play-services-ads`, which
mediation adapters need (doc/MEDIATION_SETUP.md).

## ADR-092 — The default ATT primer says "Continue" and argues for nothing · accepted (2026-12-30)

**Context.** App Review rejected one of the maintainer's apps on 2026-12-30
under Guideline 5.1.1(iv): "A message appears before the permission request,
and to proceed users press a "Got it" button. Use words like "Continue" or
"Next" on the button instead." "Got it" was this package's default since the
primer exists, together with "Allowing it helps us show ads that are more
relevant to you", an argument for one answer. An audit of the maintainer's
apps the same day found the old default, or a translation of it, in several
of them; an earlier app had been rejected for the button and the argument.

**Decision.** The defaults of `AttExplainerContent` are "About tracking", a
text that says what Apple will ask, what the permission is for and that the
choice is the user's, and "Continue". The title is no longer "Allow
tracking?": above a "Continue" button it reads as a question answered with
yes. The footnote stays. The class doc, README §5 and the CHANGELOG state the
rule, because an app's own copy is out of the package's reach.

**Rejected.** An assert or a debug warning on `continueLabel`: copy comes in
every language, so a check for "Got it" would miss the translations that were
the problem.

**Consequences.** Copy only, no API change. An app that passes no
`attExplainerContent` shows the new words after an upgrade; an app with its
own copy has to check it. Back-ported to 5.x. Guarded by
`test/consent/explainer_content_test.dart`.
