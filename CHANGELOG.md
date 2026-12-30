## Unreleased

### FIXED

- **The default ATT primer no longer breaks App Store Guideline 5.1.1(iv).**
  `AttExplainerContent()` had a "Got it" button and a text that argued for
  allowing ("Allowing it helps us show ads that are more relevant to you").
  App Review wants "Continue" or "Next" on the button before Apple's tracking
  prompt, and no argument for one answer; it rejected an app for that button on
  2026-12-30. The defaults are now "About tracking" / "Continue", with a
  neutral text. No API change. **If you pass your own `attExplainerContent`,
  check its button and text**: these defaults do not reach them.

## 6.1.0

Ad clicks reach the app, for a guard against invalid clicks (issue #21).
The click hook is additive: nothing changes for an app that does not set
it. One layout change: the small and medium native templates' slots are
now as tall as Google's templates, so those ads are no longer cut off or
squeezed (see FIXED). Requires
google_mobile_ads `^9.3.0` (see CHANGED; iOS may need a `pod update`).

### ADDED

- **`AdFlow.onAdClicked`** — called once for every click the SDK records on
  an ad ad_flow serves (a repeat click on the same ad included): interstitial,
  rewarded, rewarded interstitial and app open, and banner and native ads.
  Each `AdClickEvent` carries the `slot` (the format, as in
  `AdPaidEvent.slot`), the `adUnitId`, `isFullScreen`, and — when the SDK
  reported them — the `responseId` (the same ID means the same ad) and the
  mediation `adSourceName`. ad_flow used to receive the click and drop it, and
  an app had no other way to see it (it owns the SDK's callbacks). One device
  clicking the same ads over and over is invalid traffic that AdMob holds the
  publisher responsible for; README §6 ("Invalid clicks") describes a click
  guard built on this hook. Isolated like `onPaidEvent`: a throwing or
  rejecting callback is reported and changes nothing in ad_flow. Assignable
  at any time.
- `onClicked:` on the six controllers' constructors; `AdFlow` passes it for
  you. An `opened` banner/native overlay is not reported as a click.
- `NativeAdController.reservedHeightFor(width)` — the height a native slot
  that wide needs (below), and `platform:` on its constructor (`AdFlow`
  passes it).

### FIXED

- A callback that returns a typed `Future` which fails — e.g.
  `ads.onAdClicked = (c) => prefs.setStringList(...)`, a `Future<bool>` — is
  now contained like any other: the failure is reported once. It used to
  raise a second, uncaught `ArgumentError` ("The error handler of
  Future.catchError must return a value of the future's type"). Applies to
  every app callback (`onPaidEvent`, `onAdBlocked`, `onConsentChanged`,
  rewards).
- **The medium native template is no longer cut off.** `AdFlowNativeAd`
  gave it a 320-tall slot. Google's Android medium template is 350 dp tall
  at any width, so its call-to-action button was cut to about 10 dp; the iOS
  one is a 16:9 image of the width plus its text and button, so a wide slot
  broke its layout (the button covered the headline). The slot is now 350
  on Android and `width × 9/16 + 181` on iOS (361 at 320 wide), loading or
  loaded, and follows a width change without a reload. Measured on an Android
  emulator and an iOS simulator. A medium slot is therefore taller than
  before, and on iOS it grows with the width (narrow a wide slot with a
  `ConstrainedBox` if needed); `placeholderHeight` still overrides it. `reservedHeight` is now
  the height at 320 wide (350 on Android, 361 on iOS).
- **The small native template is no longer cut off or squeezed.**
  `AdFlowNativeAd` gave it a 90-tall slot at any width. Google's Android
  small template is a 4:1 box, a quarter of its width tall, so a wider slot
  cut off its bottom: at 891 wide (a phone in landscape, a tablet) the
  call-to-action button and half of the "Ad" badge were gone. The iOS one is
  104.3 pt tall at any width, so 90 squeezed it (a shorter button, its image
  cut). The slot is now `width ÷ 4` on Android and 104.3 on iOS, loading or
  loaded, and follows a width change without a reload. Measured on an
  Android emulator and an iOS simulator (ADR-090). An Android small slot is
  therefore shorter than before below 360 wide (80 at 320) and taller above
  it (100 at 400); `placeholderHeight` still overrides it. `reservedHeight`
  (the height at 320 wide) is now 80 on Android and 104.3 on iOS. On iOS,
  keep a small slot at most 400 wide: Google's template draws its image as a
  square a quarter of the width, which above about 417 pt is taller than the
  template, so the image is cut and Google's validator flags it.

### CHANGED

- **google_mobile_ads `^9.3.0` is required** (was `^9.2.0`). It brings the
  Google Mobile Ads iOS SDK 13.13 (`~> 13.13`: if `pod install` fails, run
  `pod update Google-Mobile-Ads-SDK google_mobile_ads` in `ios/`) and the
  Next-Gen Android SDK 1.7.0; Android's default SDK (25.5.0) and UMP are
  unchanged. Nothing in ad_flow's API changes. In a Next-Gen build the plugin
  now excludes `play-services-ads` from the whole app — check mediation
  adapters before using that experimental flag.

## 6.0.0

A **simplification** release, driven by how nine production apps actually use
ad_flow: the code those apps wrote around it — waiting for an ad to close,
mirroring frequency caps, waiting for a launch ad — moves into the package,
and the machinery none of them used goes. **Breaking**; MIGRATION.md has the
mapping (most apps change a handful of lines and delete their wrappers).

### CHANGED

- **`show()` completes when the ad CLOSES** (all full-screen formats) and
  returns an `AdShowResult`: `shown` (with `reward` for rewarded formats),
  `blockReason` (why nothing was shown) or `error`. `onReward` still fires,
  once. An ad the SDK never puts on screen completes `failed` (kind
  `timeout`) after 30 seconds; once on screen, `show()` waits for the close however long it takes.
- **Slot getters are nullable** — `ads.interstitial?.show()`; null means the
  slot is not configured for this platform. The `…OrNull` getters and
  `appOpenController` are gone (`ads.appOpen?.controller`).
- **Test ads are automatic.** `AdFlowConfig.testMode` is `bool?`; null (the
  default) serves Google's test ads in debug builds and your IDs in release.
  Test ads stand in only on platforms the slot has IDs for (debug and release
  agree on which slots exist). With `testMode: true` a slot may leave its IDs
  out (`PlatformAdUnitId()`).
- **`AdFlowBanner(adFlow:)` / `AdFlowNativeAd(adFlow:)` render nothing where
  their slot is not configured** — no slot config, or no ID for the running
  platform — the way the full-screen getters return null there. 5.x threw
  while building: a red screen in debug, a grey box in release. A debug build
  prints why. `ads.banner()` / `ads.native()` still throw `invalidConfig`,
  and a per-placement `config:` gets the same checks as the global one: an
  ID-less (`PlatformAdUnitId()`) or empty ID is refused unless `testMode:
  true`, in debug as in release.
- **App open:** `showAtLaunch({maxWait = 3 s})` replaces
  `showAtLaunchIfReady()` — it waits (bounded) for the first load, returns at
  once when no consent is stored yet or ads are disabled, stops waiting when
  the load fails (offline, no fill), and completes when the ad closes. The slot now preloads at startup. `AppOpenTriggerMode` /
  `triggerMode` → `AppOpenConfig.showOnResume` (default true).
- **`package:ad_flow/ad_flow.dart` exports only what app code uses** — 68
  types (5.x: 105). Moved to `package:ad_flow/ad_flow_testing.dart`: `AdGate`,
  `FrequencyCapPolicy`, `StoredFrequencyCapPolicy`, `FullScreenAdCoordinator`,
  `RetryPolicy`, `InMemoryKeyValueStore`, `FullScreenAdControllerBase`,
  `BannerHeightMemory`, and the seam's handles, events and load specs
  (`InterstitialHandle`, `BannerHandle`, `AdShowedEvent`, `BannerLoadSpec`,
  …). `AdSdk` itself stays, as the `sdk:` injection type. Internal now:
  `SharedPrefsKeyValueStore` (the default store) and
  `AdFlowConfig.toRequestConfig()`. None of the nine apps on ad_flow used
  these outside tests.
- An expired warm full-screen ad is replaced as soon as `canShow` sees it,
  and a show refused after holding the slot past the ad's age (a long rewarded
  intro) drops it — before, only `show()` or the expiry timer replaced it, and
  that timer does not run while the device sleeps.

### ADDED

- `AdShowResult`.
- `FullScreenAdController.canShow` — synchronous "would `show()` show an ad
  now?" (warm, unexpired, enabled, nothing else on screen, caps and pacing).
- `AdFlowConfig.usesTestAds`, `AppOpenAdManager.controller`,
  `FrequencyCapPolicy.allowsNow`, `FakeFullScreenAdHandle.showHold`.

### FOR IMPLEMENTERS

If you implement or construct these yourself (custom test doubles, a custom
cap policy): `FullScreenAdController` gained `canShow`; `FrequencyCapPolicy`
gained `allowsNow`; `AdGate` lost `settleConsentForwarding:`;
`FullScreenAdCoordinator` lost `blockingViewAdVisible`. Implementing `AdSdk`
or building a controller by hand needs `package:ad_flow/ad_flow_testing.dart`
for the handle, event and load-spec types.

### REMOVED

- `AdFlowConfig.test()` — build a normal config; test ads are automatic.
- `forwardConsent`, `MediationConsentFailurePolicy`,
  `AdFlowConfig.mediationConsentPolicy`, `AdBlockReason.consentNotForwarded`.
- `RequestConfigFailurePolicy` / `AdFlowConfig.requestConfigPolicy`: loads wait
  for the request configuration exactly when it carries policy-critical
  fields (the former `auto`).
- Runtime SSV: `setServerSideVerification` and the rewarded handles'
  `updateServerSideVerification` (config-time `ssv` stays).
- Client-side banner refresh: `BannerConfig.minRefresh`,
  `BannerAdController.minRefreshFloor` and `.revision` (AdMob refreshes
  banners server-side).
- `AdFlow.setBlockingViewAdVisible`.
- `FullScreenAdControllerBase.onLoaded()` / `finalizeLoadedHandle()` /
  `currentHandle`.
- `skipConsentPrimerIfAttDenied` (deprecated in 5.5.0).
- **The consent primer** before the GDPR form: `consentExplainer`,
  `consentExplainerContent`, `ConsentExplainerScreen`,
  `ConsentExplainerContent`, `ConsentExplainerPresenter`. With ATT after the
  GDPR flow (5.5.0), an EU user on iOS met four privacy screens in a row, and
  an App Store reviewer read primer + prompts as asking twice; Google's message
  already explains the choice. The ATT primer (`attExplainer`) stays.

## 5.6.0

The 6.1.0 `AdFlow.onAdClicked` hook and typed-`Future` callback fix,
back-ported to the 5.x line for apps not yet on 6.0 (published from the 5.x
branch; its README covers the 5.x API).

## 5.5.0

An **App Store compliance** release: the consent flow now asks Apple's
tracking question **after** the GDPR form, never before it. **Additive — every
existing call site compiles unchanged.** If you pass `attExplainer`, the order
your users see changes (below). Upgrade notes: MIGRATION.md.

### FIXED

- **Client-driven ATT ran before the GDPR form, and App Review rejects that
  (Guideline 5.1.1(iv)).** With an `attExplainer`, ad_flow showed the ATT
  primer and Apple's prompt first and the GDPR form second, so a user who
  chose "Ask App Not to Track" was then asked by the form to agree to
  tracking. Two apps built on ad_flow were rejected for it. The order is now
  the one UMP itself uses: info update → consent primer → GDPR form → ATT
  primer → ATT prompt (ADR-082).
- **No tracking question after a GDPR refusal.** When GDPR applies and the
  user refused device storage/access (TCF purpose 1) in the form, the ATT
  primer and prompt are skipped — asking would be asking for tracking twice.
  Read from the TCF record UMP stores on the device; no native code needed.
- **No tracking question before the form, even offline.** When the consent
  flow fails (no network, a form error), ATT waits for the retry that follows,
  so it can never precede a consent form shown later.

### ADDED

- `TcfConsent`, `TcfConsentReader` and `readDeviceTcfConsent()` — the TCF
  record UMP leaves on the device (iOS), for apps with a consent gateway of
  their own. `UmpConsentGateway(readTcfConsent:)` makes it injectable.

### DEPRECATED

- `skipConsentPrimerIfAttDenied` (on `AdFlow.initialize` and
  `UmpConsentGateway`) — no effect: there is no earlier ATT answer any more.

### DOCS

- README and example: UMP-driven ATT (the IDFA message in the AdMob console)
  is the recommended setup; the example now starts in the simple mode.

## 5.4.0

A **simpler integration, bigger banners** release. ad_flow now requires
google_mobile_ads 9.2.0, which finally serves Google's large anchored banner
and fixes an iOS crash; banners stop jumping each time a screen with one
opens; and the two snippets every app copied are now one argument each.
**Additive — every existing call site compiles unchanged.** One visible
change: anchored banners are taller (below). Upgrade notes: MIGRATION.md.

### CHANGED

- **google_mobile_ads `^9.2.0` is now the minimum** (was `^9.0.0`), with the
  same Flutter, Dart, Android and iOS requirements. Every current
  `gma_mediation_*` adapter already needs `^9.1.0`. 9.2.0 fixes three things
  that reach ad_flow apps:
  - **Anchored banners are Google's large format for real** — about 100–150dp
    tall on a phone in portrait, instead of ~60dp. ad_flow has always requested
    the large size (Google's recommendation for banners pinned to the top or
    bottom of the screen), but plugins up to 9.1 lost the "large" flag on the
    way to the platform. Expect a taller bottom banner; if a screen cannot
    spare the height, set `anchoredSize: AnchoredBannerSize.classic` (below)
    to keep it full width at about 60dp.
  - **An iOS crash after `AdFlow.dispose()` is gone.** With app-open
    configured, the plugin's app-state notifier called a released callback on
    the next background or foreground transition.
  - **UMP consent forms present correctly in scene-based iOS apps.**

  **iOS build note:** an app with a committed `ios/Podfile.lock` from the old
  plugin fails `pod install` (Flutter reports it as a "higher minimum iOS
  deployment version" — misleading). Run
  `cd ios && pod update Google-Mobile-Ads-SDK google_mobile_ads` once.

### ADDED

- **Ready-made presenters.** `RewardedIntroScreen.presenter(navigatorKey)`,
  `AttExplainerScreen.presenter(navigatorKey)` and
  `ConsentExplainerScreen.presenter(navigatorKey)` replace the presenter
  closures every app wrote by hand. They read the key when the screen is due
  (the package still never holds a `BuildContext`) and skip quietly when no
  navigator is mounted — no `currentContext!` crash.

  ```dart
  rewardedIntroPresenter: RewardedIntroScreen.presenter(navigatorKey),
  ```

- **`AdFlowBanner(safeArea: true)`** for the bottom bar. It keeps the banner
  clear of the home indicator and notches, and the inset collapses together
  with the banner when ads are disabled — a `SafeArea` around the banner kept
  reserving its inset after Remove-Ads, which is why the README used to wrap
  the whole bar in a `ValueListenableBuilder`. The ad is requested at the width
  left between the side insets.

  ```dart
  bottomNavigationBar: AdFlowBanner(adFlow: ads, safeArea: true),
  ```

- **`BannerConfig.anchoredSize`** — `AnchoredBannerSize.large` (the default)
  or `AnchoredBannerSize.classic`: the full-width anchored banner at its
  classic ~60dp height, for screens that cannot spare the large one. Per
  placement or as the global default. It usually earns less, and Google
  deprecated the plugin API behind it in google_mobile_ads 8.0 (it works in
  9.x; a later plugin major may remove it).

  ```dart
  BannerConfig(adUnitId: …, anchoredSize: AnchoredBannerSize.classic)
  ```

- `BannerHeightMemory` and `BannerAdController(heightMemory:)` — advanced;
  `AdFlow` wires them for you (next section).

### FIXED

- **Banners no longer jump on every screen.** An anchored banner's height is
  only known once its ad has loaded, so each newly mounted banner reserved the
  50dp floor and then grew — by 50–100dp now that it is the large format — on
  every screen that showed one: a layout shift at the moment an ad appears.
  ad_flow now remembers the height a banner rendered at for its width, and
  every later banner at that width (the next screen, a reload, a rotation
  back) reserves it from its first frame, so its ad lands without moving
  anything. The first banner of a width in a session still grows once. A slot
  whose ad is dropped while ads stay on (consent closed, a failed reload) now
  keeps its real height instead of shrinking to 50dp; Remove-Ads still
  collapses it to nothing.

### DOCS

- **Unity mediation is no longer blocked.** MEDIATION_SETUP said Unity could
  not be combined with ad_flow 5.0, because `gma_mediation_unity` required
  google_mobile_ads 8.x. Current releases (1.11.1) support 9.x — as do all the
  official adapters.
- README: a table of contents; a shorter, copy-pasteable Quick start (with
  imports) built on the helpers above; a "Choosing a banner" table covering
  large, classic, inline and fixed; an iOS upgrade note for the `pod update`;
  version-history notes moved out of the running text, and the 4.x/5.0
  "what's new" list folded into the sections it belongs to.
- NATIVE_ADS_SETUP: native ads do expire and reload (`maxAdAge`) — the page
  said they never refresh. MEDIATION_SETUP: the Unity consent-wrapper caveat
  re-checked against `gma_mediation_unity` 1.11.1 (still fire-and-forget).
- Example app: uses the presenters and `safeArea: true`.

Implementer note: no change to the `AdSdk` or handle interfaces.

## 5.3.1

A **native ad layout and reliability** patch: the native ad's slot keeps its
width before its ad comes, the full-screen show engine no longer leaks an ad or
throws past its own clean-up, and no slot re-checks or retries in a busy loop
any more. **No public API changes, no default changes, no migration** — every
existing call site compiles unchanged.

### FIXED

- **`AdFlowNativeAd` is as wide before its ad comes as once it has.** Until
  the ad loaded, the widget reserved only a height — a `SizedBox` with no width
  and no child, which is **0 wide** under a loose parent: a `Center`, an
  `Align`, a centred `Column`, a padded card. The loaded ad is a platform view,
  which takes the biggest size its constraints allow, so the slot then jumped
  to full width: the layout shift the widget's own documentation promised not
  to make. In one app the gallery's native card drew as a 16 pt strip — only
  its padding — while its ad loaded. The slot now takes the full width it is
  given, at the reserved height, in every state (loading, failed, loaded), so
  the ad's arrival moves nothing and callers no longer need to give the widget
  a width of their own. Remove-Ads still collapses it to nothing.
- **An unbounded width no longer throws.** Under an unbounded width (a `Row`
  child without `Expanded`, a horizontal list) the loaded platform view was
  given an infinite size and threw. There is no width to fill there, so the
  slot now takes the least width it is allowed (zero), as `AdFlowBanner`'s
  placeholder does; give such a slot a width (a `SizedBox`, an `Expanded`) to
  show the ad.

The slot still works under intrinsic sizing (`IntrinsicWidth`, which
`AlertDialog` wraps its content in), so a native ad in a dialog lays out as
before. See ADR-074.

- **A refused full-screen show can no longer throw past its own clean-up.**
  If releasing the screen after a refusal (consent, a frequency cap, pacing, a
  skipped or revoked intro) threw, the error skipped the show engine's guard
  and escaped `show()`. Through `AdFlow` that took a throwing listener under a
  `FlutterError.onError` that rethrows; a throwing `FullScreenAdCoordinator` of
  your own also left the slot stuck as showing. It is now caught like every
  check before it: `show()` returns `false` and the ad stays loaded. This also
  makes the package analyzer-clean on Dart 3.13, which flags the pattern
  (`unawaited_return_in_try_block`).
- **Analyzer-clean with google_mobile_ads 9.1.0 too.** 9.1.0 deprecates the
  child-directed and under-age-of-consent tags in favour of
  `ageRestrictedTreatment`, which 9.0.0 does not have. ad_flow still supports
  `^9.0.0`, so it keeps setting both tags, and 9.1.0 still applies them on
  Android and iOS: no behaviour change.
- **A show that drops its ad at the last moment no longer reports it loaded
  first.** When a full-screen show found, just before dispatch, that its ad
  could not be shown (consent changed while the show waited, or the ad
  expired), `state` went back to `AdLoaded` for a moment before the ad was
  dropped. A `state` listener that shows "as soon as loaded" could take the
  doomed ad in that moment. After a consent change the slot then started two
  loads at once, and one of the two ads was never disposed, not even by
  `dispose()`. The ad is now dropped and its replacement requested in the
  same step: `state` goes from `AdShowing` straight to `AdLoading`, and the
  slot loads once. See ADR-075.
- **A slot whose ads stay off keeps checking once a minute, however long.**
  While ads may not load (Remove-Ads bought, consent declined), a banner,
  native or full-screen slot checks again about once a minute, so it loads
  soon after ads are allowed again. The delay overflowed after about 50
  checks: within about an hour the slot started checking with no delay at
  all, over and over, for as long as ads stayed off (a busy loop, with an
  `onAdBlocked` call each time; present since 2.1.0). The delay now stays at
  `RetryConfig.maxDelay` (one minute by default) for as long as ads stay off.
  Failure retries had the same overflow, but only with `maxAttempts` set
  above 51. See the ADR-035 addendum.
- **A slot whose ads stay off never checks more than once a second.** With a
  `RetryConfig` whose `baseDelay` or `maxDelay` was under 1 ms, every backoff
  delay came out as 0 ms, so a banner, native or full-screen slot whose ads
  were off checked again with no delay at all, over and over, from its first
  check on: the same busy loop, by configuration. `AdFlow.initialize` rejects
  a zero `baseDelay` but let a sub-millisecond one through, and a controller
  given its own `RetryPolicy` is never validated. That check now waits at
  least one second, whatever the config says. The defaults (5 s, doubling up
  to one minute) and failure retries are unchanged. See ADR-076.
- **A slot whose loads keep failing waits at least a second before it starts
  over.** After its retries, a banner, native or full-screen slot whose loads
  fail (no network, no fill) waits `RetryConfig.cooldown` and tries again, for
  as long as the loads keep failing. `AdFlow.initialize` accepts a zero
  cooldown, and with no retries (`maxAttempts` 0 or 1), or with retries that
  came out as 0 ms (a `baseDelay` under 1 ms), the slot then requested a new
  ad with no delay at all, over and over: a busy loop of ad requests. A banner
  whose refreshes kept failing did the same. That wait is now at least one
  second, whatever the config says. The default cooldown (5 minutes) and the
  retries before it are unchanged. See ADR-077.

## 5.3.0

A **banner sizing** release. Fixes issue #15: an anchored adaptive banner
reserving far more vertical space than the ad it showed, with the app's own
background visible around a narrow, short creative.

**No breaking changes, no migration** — every existing call site compiles
unchanged. Two behaviours change on purpose (see BEHAVIOUR CHANGES).

### FIXED

- **An anchored adaptive banner is now sized from what the SDK actually
  rendered, not from what Dart asked for.** `google_mobile_ads` 9.0.0 cannot
  round-trip the "large" bit of an anchored adaptive size: the height query
  honours it, but the codec that sends the size back down to the platform
  writes only `(orientation, width)` and both native decoders rebuild it with
  `isLarge = false`. So Dart held the *large* height while the ad view the
  creative rendered in was built at the *classic* size — on a 426x952dp phone,
  a 67dp ad inside a 133dp box. The ~66dp remainder is unpainted by both the
  plugin and the SDK, so the app's own surface showed through it, on every
  anchored banner, whatever creative served. The seam now resolves the handle's
  dimensions via `getPlatformAdSize()` for **both** adaptive kinds. Failure
  handling is deliberately asymmetric: inline adaptive has no requested height
  to fall back on and keeps its existing semantics, while anchored adaptive
  falls back to the requested size and **never** fails or disposes a loadable
  ad over a lost size query. This also roughly halves the pre-load layout shift.
- **Test mode picked the wrong sample ad unit for adaptive banners on
  Android.** Google publishes a different demo unit per banner format, and
  `TestAdUnitIds.banner.android` was the **fixed-size** one — so an adaptive
  request was answered with fixed IAB creatives (320x50, 320x100, 468x60) that
  cannot fill an adaptive slot. The iOS entry was already the adaptive unit, so
  the pair was inconsistent and the defect was Android-only. Sample units are
  now per-format and selected by `BannerKind`, per placement.

- **A banner slot with no usable width no longer requests an ad.** The load
  was gated on the layout width being *finite*, which admits **zero**. A
  zero-width placement (a collapsed panel, a mid-animation container) still
  resolves to a valid adaptive ad size natively, so nothing refused it: a real,
  billable ad loaded and rendered in a zero-width box — an impression nobody
  can see. Now gated on a positive width; a slot that later gains one loads
  then, and a collapse/expand cycle does not re-request.

### ADDED

- **`AdFlowBanner.backgroundColor`** — an opaque colour painted **behind** the
  slot (and behind the pre-load placeholder). An adaptive slot is anchored to
  its width, so a smaller creative is centred by the SDK with the surround left
  unpainted; Google's guidance is an opaque ad-view background. Paints strictly
  under the ad, never over it, and disappears entirely while ads are disabled.
  > **Note:** `TestAdUnitIds.banner` is now an alias of `adaptiveBanner`, so its
  > **Android value changed** (`…/6300978111` → `…/9214589741`). Nothing stops
  > compiling. But if you deliberately passed `TestAdUnitIds.banner` to a
  > `BannerKind.fixed` slot — the only sample constant available before 5.3.0 —
  > switch that placement to `TestAdUnitIds.fixedBanner`. Slots that let
  > `testMode` resolve the id are selected by kind automatically.

- **`TestAdUnitIds.adaptiveBanner`, `TestAdUnitIds.fixedBanner`,
  `TestAdUnitIds.forBannerKind(kind)`** — Google's documented per-format sample
  banner units. `TestAdUnitIds.banner` is kept as an alias of `adaptiveBanner`
  (the default kind's unit), so existing references still compile.
- **`BannerConfig.defaultKind`** and an optional `kind:` on
  `AdFlowConfig.bannerAdUnitId`.

### BEHAVIOUR CHANGES

- An anchored adaptive banner's box now matches the rendered ad — typically
  about **half** its previous height on a phone. Nothing about the ad request,
  fill or revenue changes; the box was simply too tall before.
- `testMode` on Android now serves correctly-sized adaptive test creatives.

### KNOWN UPSTREAM LIMITATION

Because the plugin drops the "large" flag, Google's *large* anchored adaptive
format cannot currently be requested from Flutter at all — every anchored
request degrades to the classic size. ad_flow is now honest about that (the box
matches reality), but it cannot recover the format. There is deliberately no
standard-vs-large option, because both Dart factories produce an identical wire
message and such a knob would be inert. See ADR-073.

## 5.2.2

A focused **reliability** patch that completes the 5.2.1 cached-consent fast
path. **No public API changes, no default changes, no migration** — the change
is internal, and every existing call site compiles unchanged.

### FIXED

- **Cached-consent downgrade now invalidates inventory in flight.** When the
  fast path served a returning user on cached consent and *this* launch's flow
  then concluded ads may **not** be requested (consent lapsed and a now-required
  form was declined), 5.2.1 dropped an *already-loaded* ad but could still
  install an ad whose SDK load was **in flight** at the moment of the downgrade
  (and could let a full-screen show already waiting at an async pre-show check
  dispatch), because `recheckGate()` does nothing while a controller is
  `AdLoading`/`AdShowing` and — for a non-forwarding app — nothing bumped the
  consent generation. The downgrade now invalidates the consent generation
  before re-checking, so the completing load's own generation check and the
  final show-dispatch guard both reject the stale handle: it is disposed, never
  published as `AdLoaded`, no impression/show occurs, and the slot settles into
  an honest blocked state — with no duplicate request or retry storm, and
  balanced coordinator state. Cached-false blocking, ATT exclusion,
  `forwardConsent` fail-closed, and request-config-before-load are all
  unchanged.
- **`AdFlow.canRequestAds` reflects the accepted fast path.** The documented
  live reactive consent value now publishes `true` the moment the cached-consent
  fast path is accepted (it previously stayed `false` until the slow flow
  finished, despite ads already serving), and the full flow later reconciles it
  to its real final value (`false` on a downgrade). `whenReady` semantics are
  unchanged.

## 5.2.1

A focused **reliability** patch. **No public API changes, no default changes, no
migration** — both fixes are entirely internal, and every existing call site
compiles unchanged.

### FIXED

- **Cached-consent startup fast path.** A returning user whose *previous* session
  already made `canRequestAds()` true no longer loses ad serving while *this*
  launch's consent-info update is slow. Per Google's UMP guidance, once this
  launch's `requestConsentInfoUpdate()` has been dispatched, a valid cached
  consent lets first-frame banners/natives and full-screen preloads serve
  immediately, instead of waiting out the update (up to the 30s timeout) on slow
  or intermittent connections. The full flow still runs and publishes its final
  result; if it downgrades (consent lapsed and a now-required form was declined)
  the inventory that loaded is dropped. All ordering guarantees are preserved:
  `requestConsentInfoUpdate()` still runs every launch and no ad requests before
  it is dispatched; a first-install user (cached `false`) stays blocked until
  settled; ATT ordering and required ATT decisions are honored (the fast path is
  disabled when a client-driven ATT primer is configured); `forwardConsent`
  stays fail-closed and forward-before-init (the fast path is disabled for
  forwarding adopters, whose loads are gated on the barrier regardless);
  request-configuration-before-load is unchanged; and there are no duplicate
  consent flows or load storms.
- **Final full-screen dispatch guard.** `showEngine()` now re-verifies the cheap
  synchronous facts — ads still enabled, the loaded ad's consent generation
  still current, not expired, not disposed — immediately before the irreversible
  `handle.show()`. A `disableAds()` or consent mutation that landed during a
  prior `await` (the show-permission or frequency-cap check), or an expiry that
  crossed during a slow cap-store hydration, is deliberately skipped by
  `recheckGate()` while the controller is `AdShowing` — so the previously
  captured handle could be dispatched despite being revoked or stale. Now a
  revoked ad is dropped (not left warm under `adsDisabled`), and a stale/expired
  one is discarded and reloaded, rather than shown. Interstitial, rewarded,
  rewarded interstitial and app open are all covered; coordinator balance,
  exactly-once `show()`, reward semantics and the rewarded-interstitial intro are
  unchanged.

### DOCS

- Corrected three stale claims: the README and `AppOpenHandle` dartdoc said app
  open was "warm-start only" (5.1+ has `launchOnly` / `resumeOnly` /
  `launchAndResume` trigger modes); and the runtime-SSV helper doc implied
  load-time SSV attach is silently best-effort, when in fact an unattachable
  *configured* SSV fails the load closed.

## 5.2.0

A focused **reliability** release: two lifecycle fixes that close windows where
an ad request could go out before the SDK was ready, plus operationally-correct
SSV documentation. **Backward-compatible — no migration**, and every existing
call site compiles unchanged. This is a minor (not a patch) only because it adds
**one** small public symbol: an additive, internal-facing getter
`AdGate.isEnabled` (a synchronous mirror of the injected Remove-Ads/alive
predicate, parallel to the existing `AdGate.consentGeneration`). No types,
methods, enums or defaults were removed or changed.

### FIXED

- **No ad request is ever sent while Mobile Ads initialization is still in
  flight** — not even for a fail-open / vacuous request configuration, and not
  on the mediation `forwardConsent` path. The request-config gate previously
  honoured the fail-open `RequestConfigFailurePolicy` (the `auto` default for a
  non-policy-sensitive config) even while the real `MobileAds.initialize()` was
  still running, so a first-frame banner or native slot on a weak network /
  mediation cold-start could dispatch an ad request before the SDK had
  initialized. Fail-open now takes effect **only after init has genuinely
  completed** (a config that was attempted and failed for real); while init is
  in flight the slot blocks with `AdBlockReason.requestConfigNotApplied`. For a
  `forwardConsent` adopter — where the SDK's init only *starts* after forwarding
  succeeds, i.e. after the first config check already ran — the gate now
  **re-settles request configuration after the forwarding barrier**, so a load
  can no longer slip through on the forwarding-path init-wait timeout while init
  is still in flight. Startup stays fully non-blocking (`AdFlow.initialize()`
  returns immediately, the first frame never waits), gate waits stay bounded,
  and the ADR-028 init→`updateRequestConfiguration` ordering (and
  forward-before-init) are preserved. When init completes late, request
  configuration is applied promptly and blocked slots recover automatically — no
  app code, no long cooldown, no duplicate config calls or load storms. If init
  never completes, the UI stays usable and slots settle into an honest blocked
  state rather than sending requests or staying `AdLoading` forever.
- **The `disableAds()` in-flight-load race is closed for every format** (banner,
  native, interstitial, rewarded, rewarded interstitial, app open). A load that
  had already passed the gate but not yet received its SDK handle when
  `disableAds()` (Remove-Ads) fired could still publish the late handle as
  `AdLoaded` / keep it warm, because `recheckGate()` cannot drop an `AdLoading`
  controller. Each controller now re-reads the cheap, current permission
  synchronously — in the same turn it would publish `AdLoaded` — and, if ads
  were disabled while the request was in flight, disposes the returned handle,
  never installs it, and reports `AdBlocked(AdBlockReason.adsDisabled)`.
  `enableAds()` re-warms automatically. The existing consent-generation
  invalidation is untouched, and — because the re-check is a pure synchronous
  bool — a transient `internalError` can never wrongly drop a good loaded ad.

### DOCUMENTATION

- **Server-Side Verification (SSV) guidance is now operationally correct.** The
  README rewarded section and the `ServerSideVerification` / `OnUserEarnedReward`
  dartdoc now spell out that `onReward` is a client-side completion signal (not
  cryptographic proof), that attaching `userId`/`customData` does not prove your
  backend verified anything, and what a valuable-reward backend must do: verify
  Google's callback `signature` and `key_id`, validate the user / ad unit /
  reward / custom data, and process `transaction_id` idempotently. It documents
  the two valid fulfillment strategies (grant-then-reconcile vs. wait-for-verified
  callback), warns against double-granting from both client and server, and links
  Google's official Flutter SSV guide.

### KNOWN LIMITATIONS

- The upstream `google_mobile_ads` 9.0.0 App Open **failed-load** cleanup
  asymmetry (a failed `AppOpenAd` load is not auto-disposed by the plugin, and
  its failure callback carries no ad reference the seam could dispose) still
  exists, verified against the installed source. It is a low-severity,
  process-bounded plugin-side leak that ad_flow cannot safely fix from outside
  the seam; the honest note is retained (ADR-048 / RESEARCH.md §3). No fragile
  internal-import/reflection workaround was added.

## 5.1.1

A focused ad-surface **layout** bug-fix, prompted by real emulator screenshots.
Backward-compatible — no API changes, no migration; existing call sites keep
working unchanged.

### FIXED

- **Remove-Ads now reclaims layout space.** After `disableAds()`, a mounted
  `AdFlowBanner` / `AdFlowNativeAd` previously kept reserving its placeholder
  height. Both now collapse to a **zero footprint** immediately. In widget-first
  (`adFlow:`) mode the collapse is **synchronous** — the widgets listen to
  `adFlow.adsEnabled`, so it happens on the frame `disableAds()` is called,
  without waiting for the asynchronous controller re-check; advanced controller
  mode collapses on `AdBlocked(AdBlockReason.adsDisabled)`. `adsDisabled`
  overrides any explicit `placeholderHeight`. Re-enabling loads and renders
  normally again, with no duplicate loads, controller reminting or request
  storms.
- **Correct adaptive pre-load placeholder.** `AdFlowBanner` no longer reserves a
  speculative adaptive estimate (the old "15% of device height, clamped to
  50–90dp"). A loaded banner always uses its exact live `handle.dimensions`. Before
  load: **fixed** reserves its exact configured height; **large anchored
  adaptive** reserves the documented **50dp floor** (Google documents large
  anchored adaptive banners as 50–150dp) and then grows to the exact resolved
  size once loaded; **inline adaptive** reserves **0** (its real height is
  unknown until `onAdLoaded`). An explicit `placeholderHeight` is still honoured
  for ordinary non-loaded states, and `placeholderHeight: 0` opts into fully
  collapsed pre-load behaviour — but it is never honoured while ads are disabled.

### EXAMPLE

- Remove-Ads now visibly removes the **complete** ad surfaces: the
  `bottomNavigationBar` returns `SizedBox.shrink()` before constructing
  `SafeArea` (so no empty inset bar remains), and the native `Card` (title,
  padding and border) is hidden entirely — demonstrating that parent decorations
  must also be conditionally hidden, not just the ad. Corrected the stale App
  Open tile subtitle (the example is configured with `launchAndResume`, so it no
  longer claims "never on a cold launch").

### DOCS

- README: Remove-Ads collapses the ad widgets automatically; loaded banners use
  exact SDK dimensions; anchored adaptive uses a 50dp pre-load floor then the
  exact loaded size; inline adaptive defaults to zero before load;
  `placeholderHeight: 0` for no pre-load reservation; parent decorations must be
  hidden too. Removed the stale 15% / 50–90dp claim. No migration required —
  this is a backward-compatible layout bug fix (ADR-070).

## 5.1.0

A focused reliability + App Open UX pass. Additive and backward-compatible —
no breaking changes; existing call sites keep working, and the App Open default
is unchanged.

### NEW

- **App Open trigger modes.** `AppOpenConfig.triggerMode` selects
  `AppOpenTriggerMode.{launchOnly, resumeOnly, launchAndResume}`. Default is
  `resumeOnly` — the exact v5 behaviour.
- **Explicit cold-launch opportunity.** `AppOpenAdManager.showAtLaunchIfReady()`
  (reachable as `ads.appOpen.showAtLaunchIfReady()`), for `launchOnly` /
  `launchAndResume`. Call it from your real loading screen right before entering
  main content. It shows an **already-ready** eligible ad and **never waits** for
  network, UMP, SDK init, or a load — returns `false` immediately otherwise. It
  is **one-shot per process launch** (surviving `AdFlow` reinitialization), so a
  `false` result can never become a surprise App Open once the user is in main
  content. Cold launch is **not** faked from a lifecycle event. All existing
  consent / coordinator / cap / expiry / click-return / blocking-view /
  Remove-Ads rules stay authoritative.
- **`NativeConfig.maxAdAge`** (nullable; default 55 min, matching the
  full-screen formats; `null` disables). Native ads now expire and safely
  reload, so a long-lived screen never renders stale inventory (Google documents
  native ads as expiring after ~1 hour).
- **`AdFlowConfig.test(appOpenTriggerMode: …)`** so the example / tests can opt
  into the launch path.

### FIXED

- **Runtime SSV readiness race.** A rewarded / rewarded-interstitial ad could
  become externally ready and showable carrying a **stale** (or missing)
  server-side-verification payload: the ad published `AdLoaded` before an
  in-flight override finished re-attaching, so a state listener or an immediate
  `show()` used the previous payload; concurrent updates could also complete out
  of order. Now the loaded handle is **finalized (the override settled) BEFORE
  `AdLoaded` is published**, a re-attach failure fails the load closed, and every
  update is generation-serialized so the latest value wins regardless of native
  completion order.
- **Uncontained `AppStateEventNotifier.startListening()` rejection** in the seam
  is now contained (was an unhandled zone error on a misconfigured host).
- **`enableAds()` / `disableAds()` after `AdFlow.dispose()`** are now inert
  no-ops (they threw a "used after disposed" error before) — consistent with
  every other post-dispose call.


A post-release audit of 4.0.0 (independent adversarial verification, 25
confirmed findings) plus two release-gate corrections to the mediation
consent lifecycle. The major is driven by mediation-privacy correctness:
consent forwarding now runs **before `MobileAds.initialize()`** and fails
CLOSED, a new `AdBlockReason` case, and the removal of the conceptually
invalid `deferMediationInit`.

### BREAKING

- **`AdFlowConfig.deferMediationInit` REMOVED** (was in 4.0.0). It called the
  plugin's `disableMediationInitialization`, which — verified against
  Google's Android/iOS docs and the plugin source — is a *session-wide
  disable* of Google mediation (an A/B-testing tool: "noop once initialize()
  or the first ad request is made"), **not** a defer/resume. It could not
  achieve "set the partner flag, then let adapters come up," and disabling
  Google mediation is revenue-harming. Use `forwardConsent` instead — it now
  runs before init (below).
- **`AdSdk.disableMediationInitialization()` REMOVED** from the seam interface
  (was in 4.0.0). It backed `deferMediationInit` and has no correct use (see
  above). Affects only code that implements or subclasses `AdSdk` directly (a
  custom seam, or a test double not built on the shipped `FakeAdSdk`) — remove
  the override. Apps using the package normally never touch `AdSdk`.
- **`forwardConsent` runs BEFORE `MobileAds.initialize()`.** Mediation
  adapters initialize *during* `MobileAds.initialize()`, and AppLovin/Meta
  read their privacy flag at that point (Google: set it "before you
  initialize the Google Mobile Ads SDK"). So ad_flow gathers consent, runs
  `forwardConsent`, and only then initializes the GMA SDK. Fail-CLOSED by
  default: a failed/timed-out forward means the SDK is **not initialized**
  and loads are BLOCKED (`AdBlockReason.consentNotForwarded`), retried in the
  background; init + serving recover when forwarding succeeds.
  `unsafeFailOpen` initializes/serves anyway. UI is never blocked —
  `initialize()` returns immediately; only `whenReady`/loads wait.
  Non-adopters keep parallel init.
- **`AdBlockReason` gained `consentNotForwarded`** — exhaustive switches over
  `AdBlockReason` need the new case (or a wildcard). Non-adopters of
  `forwardConsent` never see it.

### Added

- **`forwardConsent`** on `AdFlow.initialize` — the fail-closed,
  before-initialize consent-forwarding barrier for mediation networks that do
  not read the IAB TCF string themselves (Unity MetaData, AppLovin US-state,
  Meta LDU). Its callback is **serialized** — never invoked concurrently, even
  across the internal 15s wait bound (`Future.timeout` does not cancel its
  source), and a newer consent generation's forward never applies its
  partner-SDK side effect before an older one's completes. Generation-guarded.
- **`AdFlowConfig.mediationConsentPolicy`** + `MediationConsentFailurePolicy`
  (`failClosed` default, `unsafeFailOpen` = explicit unsafe opt-out).

### Fixed (correctness / reward integrity / reliability)

- **Frequency-cap late-hydration overwrite.** `_hydrate` bounds itself with a
  5s timeout but does not cancel the underlying store reads; a store that hung
  past the timeout then resumed would overwrite the (by then authoritative)
  in-memory caps with stale persisted state — rolling back a fresh impression
  and allowing two full-screen ads back to back. A late read now MERGES
  (union history, keep the more-recent last-stamp) and never rolls memory
  back.
- **Runtime SSV in-flight race + fail-drop.** `setServerSideVerification`
  called while a load was in flight reported success but the installed ad
  carried the previous payload; it now re-applies the override to the ad the
  moment it installs. An attach failure on a warm ad now DROPS that ad (and
  warms a fresh one with the new override) instead of leaving it showable with
  stale verification.
- **Rewarded-interstitial: re-validate after the intro.** The mandatory intro
  is unbounded; a Remove-Ads purchase or the ad aging past `maxAdAge` during
  it was ignored and the ad showed anyway. `show()` now re-checks live
  permission and expiry after the intro, rolling back rather than showing.
- **Async callback + refreshed-banner isolation.** `guardedCallback` now
  contains an ASYNC callback's later rejection (an `onConsentChanged`/
  `onPaidEvent` async closure's Future no longer escapes as an unhandled zone
  error). The refreshed-banner paid-event subscription, which bypassed the
  guard, now routes through it. New `safeUnawaited` contains a rejecting
  handle `dispose()`/subscription `cancel()` during teardown.
- **`validate()` mirrors every constructor assert** (release builds strip
  asserts): `FrequencyCap.maxPerSession`/`maxPerHour >= 0`,
  `RetryConfig.maxAttempts >= 0` / `jitterFactor in [0,1]`,
  `InterstitialConfig.minActionsBetween >= 0`, `NativeConfig` exactly-one.
- **Forwarder serialization across the timeout boundary.** `Future.timeout`
  does not cancel its source, so a forwarder that outran the 15s wait could
  be invoked again by a retry while the first invocation was still running —
  and an older consent operation could apply its partner-SDK side effect
  after a newer one. The un-timeout'd source is now tracked: at most one
  `forwardConsent` runs at a time, strictly ordered.
- **Stale-consent ad invalidation.** After a consent/privacy mutation a warm
  full-screen ad or visible banner/native (requested under the old consent)
  is dropped and reloaded under the fresh gate; a full-screen ad on screen is
  not interrupted. Handled by the existing `AdController.recheckGate()` (which
  already runs after every consent mutation) via an internal consent-generation
  stamp — no new public method, no new integration step.
- **`MediationNetworkExtras`** asserts against an empty class name (a silent
  reflection no-op at request time).

### Docs

- README install constraint corrected `^3.0.0 → ^5.0.0`; the `AdBlockReason`
  cases (`requestConfigNotApplied`, `internalError`, `consentNotForwarded`)
  added to the enumeration; a "What's new" section covers the newer surfaces.
- `doc/MEDIATION_SETUP.md` documents `forwardConsent` as the recommended
  fail-closed path, `mediationConsentPolicy`, and a concrete
  `MediationNetworkExtras` example.

## 4.0.0

A production-hardening major from an independent adversarial audit of
3.0.0. Theme: **no silent failure** — collaborator faults, lost SDK
callbacks, failed policy-critical configuration and unattachable reward
verification now either recover visibly or refuse visibly, never wedge or
degrade silently. See MIGRATION.md for the short 3.x → 4.0 checklist.

### BREAKING

- **`AdBlockReason` gained cases** (`requestConfigNotApplied`,
  `internalError`) and **`AdFlowErrorKind` gained `ssv`** — exhaustive
  switches over these enums need the new cases.
- **SSV fail-closed.** A rewarded / rewarded-interstitial load whose
  configured server-side verification cannot be attached is now a FAILED
  load (`AdFlowError(ssv)`, normal retry) instead of a ready ad that
  silently lost its verification payload. Honesty note: the plugin acks the
  SSV call unconditionally native-side, so only channel-level faults are
  detectable — final confirmation is always your SSV endpoint.
- **Rewarded interstitial: atomic show reservation.** Every policy check
  (consent, per-slot AND global caps, pacing, expiry, coordinator) now runs
  BEFORE the mandatory intro, and the full-screen claim is held through it:
  accepting the intro can no longer end in "no ad, no reward", nothing can
  stack over the intro (app-open included), and a throwing intro presenter
  rolls back instead of rejecting `show()`. **Behavior change (revises
  ADR-039): the rewarded interstitial is no longer exempt from the global
  frequency cap** — its intro is an app-chosen interruption; a capped
  sequence simply never starts. Classic rewarded stays exempt.
- **Request configuration is a retried process with a failure policy.**
  `RequestConfigFailurePolicy {auto, failOpen, failClosed}` on
  `AdFlowConfig` (default `auto`): when `updateRequestConfiguration` fails
  or times out and the config carries policy-critical fields (COPPA /
  under-age tags, content rating, test device IDs), loads BLOCK visibly
  (`AdBlocked(requestConfigNotApplied)`) and recover when the retried apply
  succeeds — instead of silently sending untagged requests. A config with
  no such fields keeps failing open. The apply also never races a live SDK
  init (ADR-028 hardening; it previously dispatched right after a timed-out
  init — the exact deadlock window).
- **`AdGate` constructor:** `configReady` (future) replaced by
  `settleRequestConfig` (bounded callback).
- **Implementer note:** `AdSdk` gained `disableMediationInitialization()`;
  `FakeAdSdk` gained knobs (`ssvAttachError`, dispatch counters,
  `fullScreenRequests`). Package-provided fakes are updated; external
  `AdSdk` implementations must add the new member.

### Added

- **Per-load watchdog** — `RetryConfig.loadTimeout` (default 60s, null
  disables): the plugin has no load timeout of its own, so a lost SDK
  callback used to pin a slot at `AdLoading` for the whole session. A
  timed-out attempt fails into the normal retry path; a LATE completion is
  disposed, never installed, and can never stomp a newer attempt.
- **Per-slot `AdRequestOptions`** on every format config (keywords,
  contentUrl, nonPersonalizedAds, AdMob-adapter extras) plus
  `MediationNetworkExtras` mapped onto the plugin's mediation-extras
  mechanism.
- **`AdFlow.onConsentChanged`** — fires (isolated) after every consent flow
  or mutation: the forwarding point for per-network mediation consent APIs
  (Google does not propagate consent to non-TCF networks automatically).
- **`AdFlowConfig.deferMediationInit`** — defers mediation adapter init out
  of SDK init so pre-init privacy flags can be set after consent settles.

### Fixed (correctness / revenue / reward integrity)

- **No collaborator or app-callback throw can wedge a controller.** The
  permission gate never throws (contained → `AdBlockReason.internalError`,
  re-checked on backoff); the whole load body sits in one try; app
  callbacks (`onPaidEvent`, `onAdBlocked`, reward grants,
  `onConsentChanged`) are isolated via `FlutterError.reportError`. A
  throwing `canRequestAds()` used to pin slots at `AdLoading` forever with
  an unhandled async error.
- **Indeterminate permission never drops a live ad** — a transient channel
  hiccup during a gate re-check keeps the mounted banner/native earning;
  only definite answers (Remove-Ads, consent withdrawn) take ads down.
- **Frequency caps are memory-authoritative.** An impression recorded at
  dismiss binds the very next check from ANY controller (min-gap/hourly
  state used to be read back from storage mid-write — two full-screen ads
  could run back to back). Persistence is a serialized write-behind
  snapshot chain (no lost updates); a hanging/corrupt store degrades to
  session-only capping instead of blocking every show.
- `UmpConsentGateway.ensureCanRequestAds` honours its "never throws"
  contract on the final `canRequestAds()` read; Gma handles close their
  event streams even when the channel dispose rejects.

## 3.0.0

Two releases in one (2.2.0 was never published): the production-hardening
work from a deep 2026-07 multi-agent audit (25 confirmed findings, all
fixed), plus the API cleanup that backward compatibility had forbidden.
See MIGRATION.md for the short 2.x → 3.0 checklist.

### BREAKING

- **`AdBlocked(reason)` is a new `AdLoadState` case.** A load refused by
  policy (consent pending, Remove-Ads, withdrawal, disposed graph) now
  reports itself as a state instead of an `AdIdle` indistinguishable from
  "nothing requested yet" — the model ADR-045 documented as correct but
  could not ship in 2.x. Exhaustive switches gain one case; the controller
  still re-checks its gate and proceeds to `AdLoading` on its own.
- **Widget-first ad widgets.** `AdFlowBanner(adFlow: ads)` /
  `AdFlowNativeAd(adFlow: ads)` create AND own their controller, making the
  ADR-029 footgun (minting a controller inside `build()` → permanently
  blank ad) unrepresentable. `controller:` is now optional (advanced use).
- **`FullScreenAdController.show()` takes no reward callback** — it was
  silently ignored by interstitial and app-open. The rewarded formats keep
  `show({onReward})`.
- **`AdGate` is a pure permission gate**: the racy composed `canShow()`
  query (review finding #6) and its caps/coordinator collaborators are
  removed. Show pacing lives in the controllers, where the atomic
  `tryEnter()` is.
- **`AppOpenConfig.showOnColdStart` removed** (deprecated + ignored since
  2.1.0; it never could do anything). Banner/native slot constants renamed
  `slot` → `slotName` to match the full-screen formats.

### Added (3.0)

- `AdFlow.canRequestAds` — a `ValueListenable<bool>` with the LIVE consent
  answer: follows a late consent grant (ADR-035 retry) and a
  privacy-options withdrawal, unlike the one-shot `whenReady` snapshot.

### Fixed (correctness / revenue)

- **Banner refresh/resize races**: a rotation during an in-flight opt-in
  refresh could leak a live `BannerAd` (a native view), destroy a fresher
  right-width ad, corrupt the recorded width, or cancel the slot's only
  recovery timer (wedging it blank). `resize()` now defers to an in-flight
  refresh; the refresh completion re-validates state and reconciles a
  mid-flight width change; the failure path backs off only while a current ad
  exists.
- **Refresh swaps now actually reach the screen**: the plugin's `AdWidget`
  cannot re-point its platform view at a new ad, so an unkeyed rebuild after
  a swap kept hosting the DISPOSED ad — a permanently dead slot that still
  requested (and paid for) fresh ads. `AdFlowBanner`/`AdFlowNativeAd` now key
  the hosted subtree by handle identity, forcing a correct remount.
- **Inline-adaptive auto-refresh**: a failed post-refresh size query tore
  down the LIVE mounted banner and silently ended its revenue reporting; it
  now only fails the initial load. A refresh that resolves a *different*
  height updates the widget via the new `BannerHandle.dimensions`
  listenable (inline adaptive creatives vary per refresh).
- **Preloaded full-screen ads expire** (Google documents ~1 hour): new
  `maxAdAge` on interstitial/rewarded/rewarded-interstitial configs (default
  55 min; null disables) — stale warm ads are proactively replaced and never
  shown. App-open's 4h expiry now runs through the same shared mechanism and
  also replaces proactively.
- **Ads come DOWN when no longer permitted**: `disableAds()` (Remove-Ads),
  `dispose()`, a re-`initialize`, and a consent withdrawal through
  `ads.consent` now DROP live banner/native ads and warm full-screen
  inventory (previously only future loads were blocked — a mounted banner
  kept serving and auto-refreshing). `enableAds()` re-warms at once. New
  `AdController.recheckGate()`.
- **show() no longer holds the shared coordinator across a consent settle**:
  a network-bound consent retry could freeze every full-screen format behind
  one `show()` call for up to 30s. The show path now uses cheap live checks
  only (`AdGate.showBlockReason`).
- **View-ad click latch can no longer be stranded**: an iOS in-app overlay
  click (open→close with no foreground event) used to eat the NEXT genuine
  warm return's app-open ad. `onAdClosed` now starts a 3s grace clock;
  Android's external-browser return ordering stays suppressed.
- Raw platform-channel throws from the load *dispatch* are normalized to
  `AdFlowError` and no longer leak the constructed ad + stream controllers.
- `SharedPrefsKeyValueStore` reads type-corrupt data as absent instead of
  throwing (a throwing cap read blocked every full-screen show, with no
  self-heal).
- Consent/ATT primers wait (bounded) for the first frame, so a fast launch
  no longer silently drops the primer before the navigator mounts.
- `PrivacyOptionsButton` failures default to `FlutterError.reportError`
  instead of a silent swallow.

### Added

- **Runtime SSV**: `setServerSideVerification(ssv)` on both rewarded
  controllers — set `userId` after login and per-show `customData`; applies
  to the warm ad and future loads; throws if attaching fails.
- **Mediation observability**: `AdResponseSummary` (`handle.response` /
  `controller.response`) — winning ad source, adapter class, response ID.
  `AdPaidEvent` gains `slot` and `adSourceName` for analytics-ready
  impression logging.
- `AdFlowConfig.validate()` (run automatically): empty ad-unit strings and
  nonsensical durations fail fast at init.
- Null-safe slot getters: `interstitialOrNull`, `rewardedOrNull`,
  `rewardedInterstitialOrNull`, `appOpenOrNull`, `appOpenControllerOrNull`.
- Testing surface: `FakeBannerHandle.simulateResize`/`responseSummary`,
  `FakeFullScreenAdHandle.simulateShowFailed`/`ssvUpdates`/`ssvUpdateError`,
  `FakeAdSdk.onPrivacyOptionsFormShown`.

### Changed

- `AdFlow.consent` now returns a thin graph-aware wrapper: consent-mutating
  calls trigger a permission re-check across every controller (this is what
  makes withdrawal drop live ads). Read-only members delegate unchanged.
- Docs: `doc/MEDIATION_SETUP.md` and `doc/NATIVE_ADS_SETUP.md` rewritten for
  v2 (they still described the removed v1 API); README documents the
  emergency kill-switch pattern, the Families app-open prohibition, and
  both-platform ad unit configuration.

### For implementers of the seam interfaces (rare)

`BannerHandle` gained `dimensions`; all handles gained `response`; the
rewarded handles gained `updateServerSideVerification`; `AdController`
gained `recheckGate()`. The in-package fakes implement all of these — custom
implementations must add them.

## 2.1.1

Docs: README updated to 2.1.x; documented the diagnostic surface
(`AdBlockReason` / `onAdBlocked` / `lastBlockReason`) and the rewarded
global-cap exemption; fixed a stale skill trap. No code changes.

## 2.1.0

Behaviour and default changes from the eight judgment calls raised by the 2.0.2
audit, all approved by the maintainer. **No breaking API changes** — every
existing call site still compiles. But several DEFAULTS and BEHAVIOURS changed
deliberately; read this section before upgrading. See MIGRATION.md for the
upgrade checklist and ADR-039 … ADR-045 for the reasoning.

### Revenue

* **The global frequency cap no longer blocks user-initiated rewarded ads**
  (ADR-039). A user who tapped "watch an ad for 100 coins" 10s after an
  interstitial fired got no ad, no reward and no explanation — the shipped
  default global gap (15s) silently refused the highest-eCPM format in the
  package. The global cap now paces **involuntary** ads only (interstitial,
  app-open). Rewarded impressions are still *recorded* globally, so an
  interstitial cannot fire straight after one.
  **New:** `RewardedConfig.cap` / `RewardedInterstitialConfig.cap` (unlimited by
  default) if you do want a per-format limit.
* **App-open ads now show on the FIRST genuine warm return of a session**
  (ADR-043). The manager was consuming that return as a "cold start" the
  platform never actually emits — costing one impression in every single
  session, on both platforms. A true cold start still cannot show an ad: nothing
  is loaded yet.
* **A banner refresh no longer blanks the slot** (ADR-041). It used to destroy
  the live ad and reload from empty, so the slot went blank for the whole load —
  multi-second on a weak network, every cycle — and a refresh that merely failed
  (no-fill, routine) left it empty, having destroyed a perfectly good ad to get
  there. The replacement now loads in the background and swaps in only on
  success.

### Defaults changed

* **`BannerConfig.minRefresh` now defaults to `null` = no client-side refresh at
  all** (ADR-041). AdMob already auto-refreshes banner ad units server-side, from
  the console, **on by default**; the client timer was a second, unsynchronised
  refresh loop on the same placement — up to 2x the ad requests for no extra
  revenue. Set the refresh rate in the AdMob console. Pass `minRefresh:`
  explicitly to opt back in.
* **The frequency gap is now measured from the previous ad's DISMISS, not its
  SHOW** (ADR-040). Stamped at show time, the gap ran down while the user was
  still watching: a 30s rewarded ad under a 15s global gap used the gap up on
  screen, so an interstitial could fire the instant the user closed it — two
  full-screen ads back to back.
* **`AppOpenConfig.showOnColdStart` is deprecated and ignored** (ADR-043). It
  could never do what its name promised, and its only real effect is now the
  default. Remove it.

### Policy

* **An app-open ad no longer stacks on a banner/native ad** (ADR-042). Returning
  from a banner or native ad the user *clicked* no longer shows one — they were
  being handed a second ad the moment they closed the first. And the new
  `AdFlow.setBlockingViewAdVisible(bool)` lets the app declare that a blocking
  banner occupies the screen, so no app-open ad covers it. ad_flow cannot judge
  that itself — whether a banner is "blocking" is a question about your layout —
  so placement remains partly the integrator's job.

### Robustness

* **`AdFlow.initialize()` is now idempotent** (ADR-044). A second call used to
  build a whole new graph and leave the previous one fully alive — still
  listening to the foreground stream, still preloading, still able to show ads,
  and coordinating through its own separate coordinator, so it could not even see
  the new graph's ads. Two app-open reactors, each blind to the other. It now
  disposes the previous graph.

### New

* **`AdBlockReason` + `AdFlow.onAdBlocked` + `controller.lastBlockReason`**
  (ADR-045) — the answer to "why aren't my ads showing?". A refused load reported
  plain `AdIdle`, which is also what "nothing requested yet" looks like, so
  consent-not-gathered, Remove-Ads and a frequency cap all looked identical, and
  the package logged nothing. Deliberately **not** a new `AdLoadState` case:
  `AdLoadState` is sealed, and adding one would break every exhaustive `switch`
  in every app.
* `AdFlow.setBlockingViewAdVisible(bool)`; `BannerAdController.revision`,
  `.resize()`, `.loadedWidth`; `StoredFrequencyCapPolicy.globalCapExemptSlots`;
  `AdGate.loadBlockReason()`; `FullScreenAdCoordinator.noteViewAdOpened()` /
  `.consumeViewAdOpened()` / `.blockingViewAdVisible`.

## 2.0.2

Bug-fix release from a full adversarial audit. Every fix below is guarded by a
test that was verified failing first. No breaking API changes.

**Revenue — weak/slow networks (ADR-035)**

* **FIXED: an offline or very slow launch served ZERO ads for the entire
  session**, even after the network returned seconds later. The consent flow ran
  exactly once per launch; if its info update failed, `canRequestAds()` stayed
  false and nothing ever re-asked. A failed consent flow is now retried
  (rate-limited). A user who simply *declined* is still never re-prompted.
* **FIXED: banner and native slots mounted on the first frame stayed blank for
  5 minutes on every new install.** The consent gate resolves after the config
  gate, so the first-frame load failed fast and re-armed only after the
  5-minute failure cooldown. Loads now wait for consent to settle, and a
  gate-blocked slot re-checks with a short exponential backoff instead.
* **FIXED: a failed banner auto-refresh destroyed the live banner.** The same
  `BannerAd`'s `onAdFailedToLoad` also fires on a failed AdMob-driven refresh —
  routine on a weak network. The seam disposed the mounted ad, closed its
  paid-event stream (silently ending revenue reporting for that placement) and
  raised "Bad state: Future already completed".
* **FIXED: adaptive banners never reloaded on rotation/fold (ADR-036)** — the ad
  kept the old orientation's width for the rest of the session, including every
  refresh.

**Policy**

* **FIXED: the mandatory rewarded-interstitial SKIP button was rendered
  off-screen at large accessibility text scales (ADR-038)** — an AdMob-required
  opt-out became unreachable. The consent/ATT primers became un-escapable dead
  ends the same way. All three screens now scroll.
* **FIXED: a raw platform error from ATT aborted the whole consent flow
  (ADR-034)** — no info update, no GDPR form, no privacy-options entry point.
  ATT and GDPR are independent regimes: ADR-031 established that an ATT
  *denial* must not suppress a required form; an ATT *crash* must not either.
* **FIXED: a failed/timed-out consent flow hid the privacy-options entry
  point** while ads kept serving from cached consent (invariant 2 / GDPR).
* **FIXED: an inline adaptive banner whose height could not be resolved was
  rendered in a zero-height box** — a loaded, billable, unviewable impression.

**Robustness (ADR-034, ADR-037)**

* **FIXED: a throwing frequency-cap store or gate inside `show()` left the
  full-screen coordinator claimed forever**, permanently blocking *every*
  full-screen format for the session.
* **FIXED: a `PlatformException`/`MissingPluginException` from any `load()`
  pinned that slot at `AdLoading` forever** with no retry armed.
* **FIXED: a device clock that was ahead when an ad showed blocked every
  full-screen ad forever, across restarts.** Future-dated timestamps are now
  ignored and pruned.

**Docs**

* Documented the required iOS `SKAdNetworkItems` (missing entries cost iOS
  revenue silently) and clarified that client-driven ATT and the AdMob console
  IDFA message are mutually exclusive.
* Fixed the §7 testing snippet, which crashed verbatim under non-blocking init.

**Testing**

* `FakeAdSdk` gains `onConsentInfoUpdate` for modelling an offline launch that
  later recovers.

## 2.0.1

- Docs: added a "Set up with AI" README section with copy-paste new-setup and v1→v2 migration prompts. No code changes.

## 2.0.0

Ground-up rewrite targeting `google_mobile_ads ^9.0.0`. **Breaking** — see
[MIGRATION](MIGRATION.md) for the field-by-field and
symbol-by-symbol mapping.

* **NEW**: Rewarded interstitial format with the policy-mandated intro/skip
  screen enforced by construction (`RewardedIntroScreen` + injected presenter).
* **NEW**: Frequency capping — per-format time/count caps AND a global
  cross-format cap, persisted across restarts.
* **NEW**: Interstitial user-action pacing (`recordUserAction` +
  `minActionsBetween`), opt-in by first use.
* **NEW**: Server-side verification options for rewarded formats.
* **NEW**: `onPaidEvent` impression-level revenue callback for every format.
* **NEW**: `package:ad_flow/ad_flow_testing.dart` ships `FakeAdSdk` so apps
  can unit-test their ad integration.
* **NEW**: Experimental Next-Gen GMA SDK opt-in on Android via
  `--dart-define=USE_NEXT_GEN_SDK=true` (no Dart changes).
* **NEW**: Non-blocking `AdFlow.initialize()` — builds the graph synchronously
  and returns immediately; consent/ATT/SDK-init run in the background. Render
  your first frame at once (no `FutureBuilder<AdFlow>` spinner). Optional
  `Future<bool> ads.whenReady` awaits the consent gate. Nothing loads before
  the gate opens (ADR-032).
* **NEW**: Opt-in consent & ATT priming screens — the v2 equivalent of v1's
  `initializeWithExplainer`, now decoupled from `BuildContext` via presenters
  (`attExplainer`/`consentExplainer` on `initialize`, ready-made
  `AttExplainerScreen`/`ConsentExplainerScreen`). Supplying `attExplainer`
  enables client-driven ATT (iOS). Additive — pass nothing for today's
  UMP-driven behaviour (ADR-030).
* **IMPROVED**: Architecture — dependency injection everywhere, no static
  global config; one `AdSdk` seam is the only door to the plugin; state is
  `ValueListenable<AdLoadState>`.
* **IMPROVED**: Consent — UMP wrapped once into `ConsentGateway` Futures;
  ATT handled by UMP (dependency on `app_tracking_transparency` removed);
  consent failures degrade gracefully with a typed `lastError`.
* **IMPROVED**: Retries — exponential backoff with jitter, cooldown, then
  automatic re-arm (v1 never re-armed banner/native loads).
* **FIXED**: App-open ads no longer fire after Control Center / permission
  dialogs / app switcher (v1 treated iOS `inactive` as backgrounding);
  foreground detection now uses `AppStateEventNotifier`; 4-hour expiry
  enforced with discard-and-reload.
* **FIXED**: `isUsingTestAds` false positives — test mode is an explicit
  config flag, never derived from resolved IDs.
* **BREAKING**: Requires Flutter ≥ 3.38.1, Dart ≥ 3.10, iOS 13+,
  Android minSdk 24 / compileSdk 36 (from google_mobile_ads 9.x).
* **BREAKING**: All v1 managers, mixins, Easy* widgets and the broad
  `google_mobile_ads` re-export are gone — see MIGRATION §7.

## 1.3.18

* **NEW**: `EasyBannerAd` now supports optional `SafeArea` wrapping ([#6](https://github.com/faizahmaddae/ad_flow/pull/6))
  - Added `useSafeArea` parameter (default: `true`) to prevent extra black space
  - Set to `false` when the banner is already inside a `SafeArea` or `Scaffold` that handles insets
  - Works for fixed-size, adaptive, and collapsible banners
* **IMPROVED**: Extracted `_wrapWithSafeArea()` helper in `EasyBannerAd` for cleaner SafeArea logic
* **IMPROVED**: Test suite expanded to 1035 tests
* **IMPROVED**: Branch protection enabled on `main` (requires PR review before merge)

## 1.3.17

* Re-release of v1.3.16 (no code changes)

## 1.3.16

* **FIX**: App Open ad no longer shows immediately after closing an interstitial or rewarded ad
  - OS lifecycle (`paused → resumed`) from fullscreen ad overlays was mistaken for a real foreground event
  - Added fullscreen-ad suppression with 5-second grace period in `AppLifecycleReactor`
  - `InterstitialAdManager` and `RewardedAdManager` now signal showing/dismiss to the reactor
* **IMPROVED**: Example launcher now distinguishes "initialized" from "can request ads"
  - Shows 3 states: Initializing, Initialized (No Consent), AdFlow Ready
  - No longer shows "Initializing…" forever when consent is denied
* **IMPROVED**: Test suite expanded to 1031 tests

## 1.3.15

* **IMPROVED**: Comprehensive README rewrite with step-by-step integration guide
  - Added callbacks reference tables for all 5 ad types
  - Added status listeners documentation
  - Added `ignoreCooldown` interstitial example
* **IMPROVED**: Restructured example app with focused per-ad-type demos
  - Launcher menu with navigation to Banner, Interstitial, Rewarded, Native, App Open examples
  - All-in-one demo page retained for quick overview
* **IMPROVED**: Added CI/CD with GitHub Actions
  - Automated format, analyze, and test on push/PR
  - Auto-publish to pub.dev on version tag push
* **IMPROVED**: Expanded test suite to 1015 tests
* **INTERNAL**: Added `AdSdk` abstraction and `AdManagerMixin` for testability
* **INTERNAL**: Added `PrivacyRequirementMixin` for consent checks

## 1.3.14

* **NEW**: Non-blocking initialization for instant app startup
  - App can start immediately without waiting for AdFlow to initialize
  - Ads load in background while users interact with the app
  - Dramatically improves user experience on slow networks
* **NEW**: `waitForInit()` method - waits for initialization to complete
  - Returns `Future<bool>` indicating if ads can be requested
  - Returns immediately if already initialized
  - Use for fullscreen ads (interstitial, rewarded) before showing
* **NEW**: `initStream` - broadcast stream that emits when initialization completes
  - Widgets can subscribe and react when AdFlow becomes ready
  - Useful for complex scenarios requiring custom ad loading
* **IMPROVED**: `EasyBannerAd` and `EasyNativeAd` are now fully reactive
  - Automatically subscribe to `initStream` on mount
  - Auto-load ads when AdFlow initialization completes
  - No code changes required - existing widgets work seamlessly
* **IMPROVED**: Test coverage expanded from 309 to 328 tests
  - Added tests for `waitForInit()` behavior
  - Added tests for reactive widget initialization
  - Added tests for stream subscription cleanup

## 1.3.13

* **FIX**: Ad managers now properly guard against dispose-during-retry crashes
  - Added `_isDisposed` flag to `InterstitialAdManager`, `RewardedAdManager`, `AppOpenAdManager`, `NativeAdManager`
  - Retry loops now exit early if manager is disposed mid-operation
  - Prevents `setState() called after dispose()` errors in edge cases
* **FIX**: Status listener iteration is now safe from concurrent modification
  - All ad managers now use `List.of()` when notifying listeners
  - Prevents `ConcurrentModificationError` if listener removes itself during callback
* **FIX**: Removed unnecessary `meta` import in `ad_service.dart`
* **IMPROVED**: Test coverage expanded from 227 to 309 tests
  - Added comprehensive tests for `EasyPrivacySettingsButton` and `PrivacySettingsListTile`
  - Added dispose guard tests for all ad managers
  - Added listener safety tests for concurrent modification scenarios

## 1.3.12

* **FIX**: Splash screen remains too long when AdMob initialization is slow ([#4](https://github.com/faizahmaddae/ad_flow/issues/4))
  - Added smart timeouts with sensible defaults to prevent indefinite blocking
  - `consentNetworkTimeout` (default: 10s) - Timeout for consent info network request, falls back to cached status
  - `sdkInitTimeout` (default: 8s) - Timeout for Mobile Ads SDK initialization, retries in background
  - `coldStartAdTimeout` (default: 3s) - Timeout for cold-start app open ad loading
  - Consent dialogs are NOT affected - they always wait for user interaction (compliance)
  - Zero code changes required - existing apps get faster initialization automatically
* **IMPROVED**: Background retry for SDK initialization if timeout occurs
* **IMPROVED**: Cold-start app open ads now use bounded timeout instead of blocking indefinitely

## 1.3.11

* **FIX**: `AppOpenAdManager.addStatusListener` callback now fires correctly ([#3](https://github.com/faizahmaddae/ad_flow/issues/3))
  - Status listeners were not notified when using `showAdIfAvailable()`
  - Now properly calls `_notifyStatusListeners()` on show/dismiss/fail events
* **FIX**: iOS App Store rejection for GDPR shown after ATT denial ([#2](https://github.com/faizahmaddae/ad_flow/issues/2))
  - Added `skipGdprConsentIfAttDenied` config option (default: `true`)
  - When user selects "Ask App Not to Track", GDPR consent UI is skipped
  - Prevents Apple Guideline 5.1.1 rejections
  - Set to `false` if you legally require showing GDPR consent regardless of ATT
* **NEW**: `ConsentManager.lastAttStatus` and `isAttDenied` getters
  - Access the iOS ATT authorization status after consent gathering

## 1.3.10

* **NEW**: `EasyBannerAd` now supports custom ad sizes
  - Use `EasyBannerAd(adSize: AdSize.mediumRectangle)` for fixed-size banners
  - Supports all standard sizes: `banner`, `largeBanner`, `mediumRectangle`, `leaderboard`, etc.
  - Fixed-size banners skip orientation handling for better performance
  - Priority: `adSize` > `collapsible` > adaptive (default)

## 1.3.9

* **FIX**: Export `BannerAdListener` from `google_mobile_ads` (fixes [#1](https://github.com/faizahmaddae/ad_flow/issues/1))
  - Allows users to create custom-sized `BannerAd` instances directly
* **NEW**: Added `BannerAdManager.loadBanner()` method for custom ad sizes
  - Load banners with specific sizes like `AdSize.mediumRectangle` (300x250) for dialogs
  - Same consent/disabled checks and callbacks as `loadAdaptiveBanner()`

## 1.3.8

* **NEW**: Mediation support for third-party ad networks
  - Added `MediationHelper` class for forwarding consent to mediation networks
  - Built-in support for Unity Ads and AppLovin with convenience methods
  - Register custom adapters for any mediation network
  - Consent auto-forwarded during `initialize()` / `initializeWithExplainer()`
  - See `doc/MEDIATION_SETUP.md` for complete integration guide
* **DOCS**: Added comprehensive mediation documentation
* **IMPROVED**: Updated copilot-instructions.md with mediation patterns

## 1.3.7

* **FIX**: `NativeAdWidget` now respects `AdsEnabledManager.isDisabled` on initial build
* **IMPROVED**: Added comprehensive tests for `EasyNativeAd` and `NativeAdWidget` ads-disabled behavior

## 1.3.6

* **NEW**: `EasyNativeAd` now collapses when ads fail to load (no more empty white space)
  - Added `hideOnLoading` parameter (default: `true`) - collapses while loading
  - Added `hideOnError` parameter (default: `true`) - collapses on load failure (e.g., no fill)
  - Set to `false` to show loading/error widgets with reserved height
* **FIX**: Removed double semicolon in `BannerAdManager` causing static analysis warning
* **IMPROVED**: Better UX for fixed-height layouts like `bottomNavigationBar`

## 1.3.5

* **FIX**: All ad managers now respect `AdsEnabledManager.isDisabled` state
  - `loadAd()` and `showAd()` check disabled state before proceeding
  - Fixes race condition where `disableAds()` in `onComplete` was too late
  - Affected managers: `BannerAdManager`, `InterstitialAdManager`, `RewardedAdManager`, `AppOpenAdManager`, `NativeAdManager`
* **DOCS**: Updated copilot-instructions.md with timing warning for disabling ads

## 1.3.4

* **FIX**: Applied `dart format` to all files for pub.dev static analysis compliance

## 1.3.3

* **IMPROVED**: Code quality improvements across all ad managers
  - Extracted magic numbers to named constants for better maintainability
  - Added explicit types for improved type safety in `AdFlowConfig`
  - Fixed potential memory leaks in dispose methods (banner, interstitial, app open)
* **IMPROVED**: Selective ad type preloading
  - `preloadAds()` now only preloads ad types that have real IDs configured
  - Added `hasBannerConfigured`, `hasInterstitialConfigured`, etc. getters
  - Use only the ad types you need without loading unnecessary ads
* **FIX**: `reset()` now properly calls `AdFlowConfig.resetCurrent()`
  - Previously config state persisted after reset, now fully resets
* **FIX**: Status listeners properly cleaned up in dispose methods
* **IMPROVED**: Simplified example files
  - Replaced complex demo pages with two clean, reactive examples
  - `example_with_explainer.dart` - GDPR-friendly with explainer dialog
  - `example_without_explainer.dart` - Direct initialization
  - Both examples demonstrate reactive UI with status listeners

## 1.3.2

* **NEW**: Centralized error handling with `AdFlowError` and `errorStream`
  - Subscribe to `AdFlow.instance.errorStream` for all ad-related errors
  - Use `AdFlow.instance.setErrorCallback()` for simpler callback-based handling
  - Errors include type, code, message, ad unit ID, and timestamp
  - Supports logging to analytics, crash reporting, or custom UI
* **NEW**: Comprehensive native ad factory documentation
  - Added `doc/NATIVE_ADS_SETUP.md` with platform code examples
  - Android (Kotlin) and iOS (Swift) factory implementations
  - Layout XML and XIB templates
* **BREAKING**: Removed deprecated `AdConfig` class
  - Use `AdFlowConfig.current` for static access to config values
  - Use `AdFlow.instance.config` for instance-based access
  - Cleaner API with no deprecation warnings
* **IMPROVED**: Simplified consent flow to match Google's official samples
  - Sequential popup handling prevents stacking
  - Explainer dialogs only shown when consent is actually needed

## 1.3.1

* **NEW**: Added `AdFlow.instance.reset()` for testing
  - Enables proper unit testing of singleton state
  - Clears all managers and resets initialization
* **FIX**: Fixed barrel export to use correct file (`ad_service.dart`)
* **FIX**: Fixed `use_build_context_synchronously` warnings in `BannerAdManager`
* **IMPROVED**: Added lazy initialization for ad managers
  - Managers only created when first accessed
  - Better memory efficiency for apps using subset of ad types
* **IMPROVED**: Expanded test coverage from 140 to 185 tests
  - Added `AdFlow` singleton tests
  - Added `EasyBannerAd` widget tests
  - Added `ConsentManager` tests
* Removed duplicate `ad_flow_service.dart` file

## 1.3.0

* **NEW**: Added `EasyPrivacySettingsButton` widget for GDPR compliance
  - Auto shows/hides based on privacy options requirement
  - Opens official Google privacy options form
  - Customizable text, icon, and style
* **NEW**: Added `PrivacySettingsListTile` for settings screens
* **FIX**: `initializeWithExplainer()` now properly checks AdsEnabledManager
  - Previously skipped "Remove Ads" check, now matches `initialize()` behavior
* **FIX**: `isPrivacyOptionsRequired()` now returns correct cached value
  - Was incorrectly returning `canRequestAds` instead of privacy options status
* Added production example with complete implementation guide
* Updated documentation with privacy button usage examples

## 1.2.0

* **NEW**: Added `RewardedAdManager` for rewarded video ads
  - Watch ads to earn in-app rewards (coins, lives, etc.)
  - Automatic preloading and retry logic
  - Reward callbacks with type and amount
  - Status listeners for UI updates
* Added `androidRewardedAdUnitId` and `iosRewardedAdUnitId` to `AdFlowConfig`
* Added `TestAdUnitIds.rewarded` for testing
* Re-exported `RewardedAd` and `RewardItem` from google_mobile_ads
* Updated example app with rewarded ads demo page

## 1.1.0

* **BREAKING**: Added `AdFlowConfig` for runtime configuration of ad unit IDs
* Users can now configure ad unit IDs without modifying package source code
* Added `AdFlowConfig.testMode()` factory for easy development/testing setup
* Added `TestAdUnitIds` class with Google's official test ad unit IDs
* `AdConfig` is now a proxy that reads from `AdFlowConfig`
* Updated example app to demonstrate new configuration pattern

## 1.0.2

* Added explicit platform support declaration for Android and iOS

## 1.0.1+1

* Code formatting fixes for pub.dev static analysis compliance

## 1.0.1

* Initial release
* Banner ads (adaptive and collapsible)
* Interstitial ads with cooldown management
* App open ads with lifecycle handling
* Native ads with factory support
* GDPR/ATT consent management via UMP SDK
* iOS App Tracking Transparency support
* Remove Ads feature with persistence
* Multi-language consent dialogs (English, Spanish, Persian)
