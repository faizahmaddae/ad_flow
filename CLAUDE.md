# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`ad_flow` (v6.1.0; the docs folder history says "v2" — same architecture) — a Flutter package that wraps **`google_mobile_ads ^9.3.0`** (AdMob) into a policy-compliant, DI-based ad layer: banner, interstitial, rewarded, rewarded-interstitial, native and app-open ads, plus UMP consent and (opt-in) iOS ATT. Android + iOS only. Also depends on `app_tracking_transparency` (iOS ATT, opt-in mode) and `shared_preferences` (frequency-cap persistence).

v2 is a ground-up rewrite: **no global singletons** (config and collaborators are injected). Public entry point is `AdFlow.initialize(config, {...}) → Future<AdFlow>`; `AdFlow.instance` is only a thin convenience pointer to the last-initialized instance.

## Read these FIRST (the real operating manual)

Before writing any code, **load the `ad-flow-builder` skill** and read, in order:
`docs/ad_flow_v2/PROGRESS.md` (short: where things stand + next step) → `REVIEW_2026-11.md` (why 6.0 looks the way it does) → `ARCHITECTURE.md` (the layer contract) → `DECISIONS.md` (short: an index of ADR-001…083, whose full text is in `archive/DECISIONS_v2-v6.md` — grep the number — plus new records from ADR-084; do not relitigate) → `RESEARCH.md` (ground-truth `google_mobile_ads` 9.x / UMP / AdMob-policy facts — trust it, don't re-research). The skill's §2 (invariants) and §6 (traps) are load-bearing. `MIGRATION.md` maps every major's public API.

## Commands

```bash
flutter analyze                                   # MUST be clean (0 issues) before moving on
flutter test                                      # full suite (~680 tests)
flutter test --concurrency=2                      # use if the runner OOM-kills (exit 137)
flutter test test/facade/ad_flow_test.dart        # one file
flutter test --plain-name 'CONFIG-BEFORE-LOAD'    # one test/group by name substring
dart format .                                     # required before publish (pana scores it)
cd example && flutter build apk --debug           # verify the example builds (Android)
dart pub publish --dry-run                        # publish check (docs/ + .claude/ excluded via .pubignore)
pana --no-warning .                               # package score (target 160/160)
git tag -a vX.Y.Z -m "ad_flow X.Y.Z" <sha> && git push origin vX.Y.Z   # release: publish.yml publishes (never `dart pub publish`)
```

Lints (in `analysis_options.yaml`, on top of `flutter_lints`): `unawaited_futures`, `close_sinks`, `cancel_subscriptions`, `avoid_print`, `prefer_final_locals`. `build/**` is excluded from analysis (Flutter ≥3.47 adds that exclude itself on `pub get`; it is committed so the tooling stops rewriting the file).

Workflow: **verify by running** — after each change, `flutter analyze` clean + `flutter test` green before continuing. Ship small vertical slices; commit per slice; keep the tree green. Update `PROGRESS.md` at session end (skill §4 handoff protocol). Commits and PRs carry no AI attribution (no `Co-Authored-By` trailer).

## Architecture (the big picture)

Layered, bottom-up — **also the build order**. A layer may depend only on the layers below it, through their interfaces:

```
widgets      AdFlowBanner, AdFlowNativeAd, PrivacyOptionsButton, {Att,Consent,RewardedIntro}Screen
facade       AdFlow (composition root + ergonomic API)          lib/src/facade/ad_flow.dart
lifecycle    AppOpenAdManager (foreground detection)
controllers  Banner/Interstitial/Rewarded/RewardedInterstitial/Native/AppOpen (+ FullScreenAdControllerBase)
policies     RetryPolicy · FrequencyCapPolicy · AdGate · FullScreenAdCoordinator · KeyValueStore
consent      ConsentGateway (UmpConsentGateway) — wraps UMP + client-driven ATT
config       AdFlowConfig + per-format configs, AdPlatform
seam         AdSdk  (GmaAdSdk real · FakeAdSdk test)   ← the ONLY door to google_mobile_ads
```

**The SDK seam is the single most important structural rule (invariant 8).** `lib/src/seam/gma_ad_sdk.dart` is the *only* file that imports `google_mobile_ads` (and `app_tracking_transparency`). Everything above it talks to the interface `AdSdk` and is fully unit-testable with `FakeAdSdk` (shipped publicly in `lib/ad_flow_testing.dart`). This is enforced by `test/architecture/seam_boundary_test.dart` — respect it, or those tests fail.

`AdFlow.initialize` is the composition root: it builds the whole graph (seam → consent → policies → controllers → lifecycle), then runs startup in the background. `lib/ad_flow.dart` is the app-facing barrel, pinned by `test/architecture/public_api_test.dart` (ADR-084): export there only what app code needs; internals and test doubles go in `lib/ad_flow_testing.dart`.

### Invariants (non-negotiable — each maps to real revenue or a policy/ban risk; full text in skill §2, each has a guarding test)

1. Consent gates every load — no `load()` before `canRequestAds()` is true (and, since ADR-033, before request configuration is applied — see below).
2. Privacy-options entry point surfaced when UMP requires it (reactive, via `ValueListenable`).
3. App-open: warm-start only, 4h expiry, never over another full-screen ad / banner.
4. Interstitials at natural breaks only; per-format + global frequency caps.
5. Rewarded interstitial: mandatory intro + skip screen first (enforced by construction).
6. No hardcoded production ad-unit IDs in `lib/`; test-mode from an explicit flag, not resolved IDs.
7. Single-use full-screen ads: show once, dispose in the dismiss/fail callback, reload the next immediately.
8. The SDK seam is the only door to the plugin (above).
9. No global mutable state (the sole sanctioned static is the `AdFlow._instance` pointer).

## Repo-specific behavior a new instance won't guess

- **6.0 public API in one breath (ADR-083):** `show()` completes when the ad CLOSES and returns `AdShowResult`; `canShow` is the sync hint; slot getters are nullable (`ads.interstitial?.show()`); `ads.appOpen?.showAtLaunch(maxWait:)` waits for the launch ad; `testMode` null = test ads in debug. Tests assert a dispatch with `dispatch()` from `test/support/show.dart` — awaiting a dispatched show hangs until the test simulates the close.
- **6.1 additions (ADR-088…091):** `ads.onAdClicked` reports every click the SDK records (`AdClickEvent`, all six formats, isolated like `onPaidEvent`); native template slots are as tall as Google's templates (`NativeAdController.reservedHeightFor(width)`: medium 350 on Android / `width × 9/16 + 181` on iOS, small `width / 4` / 104.3); `google_mobile_ads ^9.3.0` is the floor.
- **Two release lines, both tag-triggered.** `main` is 6.x. `5.x` (cut at `v5.5.0`) carries back-ports for apps still on `^5`: PR into `5.x` (unprotected, no `--admin`), then an annotated `v5.*` tag on its merge commit. `ci.yml` runs on both; `publish.yml` publishes any `vX.Y.Z` tag after checking it against `pubspec.yaml`.
- **Consent order: the GDPR flow first, Apple's tracking question last (ADR-082).** The old ATT-first client flow got two of the maintainer's apps rejected under App Store Guideline 5.1.1(iv). ATT is skipped after a GDPR purpose-1 refusal (TCF read via `SharedPreferencesAsync`, iOS) and deferred when the GDPR flow failed. Never reintroduce ATT-first.
- **The 2026-11 review and the v6 plan** live in `docs/ad_flow_v2/REVIEW_2026-11.md` — read it before changing the public API. Real usage data comes from the maintainer's apps (paths in skill §6).
- **Init is NON-BLOCKING (ADR-032/033).** `AdFlow.initialize()` builds the graph synchronously and its `Future` completes on the next microtask, **before** consent — consent/ATT/SDK-init/request-config all run in the background. **Never gate the first frame on it** (that was v1's splash hang). Render your UI immediately; ads/consent/ATT appear over it. `AdFlow.whenReady` (`Future<bool>`) is the optional await for the consent result — never required, never gate UI on it. No ad request goes out before request configuration is applied **and** the consent gate opens — `AdGate.canLoad` awaits a `_configApplied` gate (bounded by a timeout so a hung config degrades open, never hangs).
- **Presenter pattern, never `BuildContext`.** The ATT primer and the rewarded intro are shown via app-supplied `Future` callbacks (`attExplainer`, `rewardedIntroPresenter`; there is no consent primer since 6.0, ADR-086) that resolve `navigatorKey.currentContext` *themselves*. The package never holds a `BuildContext`. A broken presenter is caught, recorded on `lastError`, and the real prompt/form still proceeds.
- **Create banner/native controllers ONCE** (a `State` field, never inside `build()`) — each `ads.banner()`/`ads.native()` mints a fresh controller and starts a new load (ADR-029). The widgets defend against a swap via `didUpdateWidget`, but one stable controller per placement is the correct usage.
- **`updateRequestConfiguration` must run AFTER `initialize()` completes**, never concurrently — the plugin services it synchronously on the platform thread and racing init's background bootstrap deadlocks a cold device (ADR-028; this cost a multi-round misdiagnosis — see skill §6).
- **Concurrency guards are synchronous-check-then-synchronous-write.** A check-then-`await`-then-write is a race (ADR-024); load/show guards write state before the first `await`, and the `FullScreenAdCoordinator` uses a synchronous `tryEnter()`.
- **`ink_sparkle.frag ... Expected 2, got 1` on a widget test = stale shader cache**, not a regression — `flutter clean && flutter pub get`, then re-run.
- Testing the real `GmaAdSdk` seam needs the plugin's own private test infrastructure (mock method-channel on a fresh `AdInstanceManager`) — see `test/seam/gma_ad_sdk_test.dart`. Most logic is tested at the `FakeAdSdk` level instead.
