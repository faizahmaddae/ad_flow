# Native Ads with ad_flow

ad_flow supports both of the plugin's native-ad rendering paths:

| Path | Native code needed | When to use |
|------|--------------------|-------------|
| **Templates** (`NativeConfig.templateKind`) | none | Default. Google's small/medium templates, styled from Dart. |
| **Platform factories** (`NativeConfig.factoryId`) | yes (Kotlin/Swift) | Full custom layout control. |

Provide **exactly one** of `templateKind` or `factoryId`.

## Path A — templates (no native code)

```dart
final ads = await AdFlow.initialize(AdFlowConfig(
  nativeAd: const NativeConfig(
    adUnitId: PlatformAdUnitId(android: 'ca-app-pub-…/1', ios: 'ca-app-pub-…/2'),
    templateKind: NativeTemplateKind.medium, // or .small
  ),
));
```

```dart
// Recommended: the widget creates and owns its controller — the
// "controller minted inside build()" footgun cannot happen.
AdFlowNativeAd(adFlow: ads)

// Advanced (share the controller with other widgets): create it ONCE, never
// inside build().
class _MyScreenState extends State<MyScreen> {
  late final _native = ads.native();

  @override
  Widget build(BuildContext context) =>
      AdFlowNativeAd(controller: _native, ownsController: true);
}
```

`AdFlowNativeAd` reserves its slot up front — the full width it is given, at
the height Google's template needs for that width — and hosts the loaded ad
in that same box, so nothing shifts when it arrives. Small: a quarter of
the width on Android (90 at 360 wide, 100 at 400); 104.3 on iOS at any
width. On iOS keep a small slot at most 400 wide (`ConstrainedBox(maxWidth:
400)`): Google's template draws its image as a square a quarter of the
width, which above about 417 pt is taller than the template, so the image is
cut and Google's validator flags it. Medium: 350 on Android at any width; on
iOS a 16:9 image of the width plus 181 (361 at 320 wide, 406 at 400), so a
wide iOS slot is tall — give it a narrower width (`ConstrainedBox(maxWidth:
400)`) if that is too much. Factory rendering: 100. Override with
`placeholderHeight`; a shorter slot cuts off the bottom of the ad on Android
(the call-to-action button first) and, on iOS, squeezes the small template
(a shorter button, its image cut) or drops the medium one's last body lines
or breaks its layout. Give it a bounded width: under an
unbounded one (a `Row` child without `Expanded`, a horizontal list) it lays
out zero wide. It loads through the consent/config gate like every other
format, and disposes the controller with the widget when `ownsController` is
true. Native ads are not auto-refreshed by AdMob; they do expire
(`NativeConfig.maxAdAge`, default 55 min) and reload then, and you can call
`controller.reload()` for a new one at any time.

## Path B — platform factories (custom layouts)

1. Implement a `NativeAdFactory` per layout on each platform and register it
   with the plugin under a **factory ID**. This is plain `google_mobile_ads`
   machinery — ad_flow adds nothing on the native side — so follow Google's
   guide, which includes complete Kotlin/Swift/XML examples:
   <https://developers.google.com/admob/flutter/native/platform-views>

   Registration happens in `MainActivity`/`AppDelegate`, e.g. (Android):

   ```kotlin
   GoogleMobileAdsPlugin.registerNativeAdFactory(
     flutterEngine, "myFactoryId", MyNativeAdFactory(context)
   )
   ```

2. Point the slot at the factory:

   ```dart
   nativeAd: const NativeConfig(
     adUnitId: PlatformAdUnitId(android: '…', ios: '…'),
     factoryId: 'myFactoryId',
     factoryExtras: {'accentColor': '#FF6B35'}, // optional, passed through
   ),
   ```

3. Host it exactly as in Path A (`AdFlowNativeAd(adFlow: ads)`, or the
   advanced controller form); pass `placeholderHeight`
   matching your layout (the default reservation for factory rendering is
   100 logical px).

## Policy notes (native ads have their own rules)

- The ad must be **clearly distinguishable** from your content: the AdChoices
  icon and the "Ad" attribution must remain visible and unobstructed (the
  templates handle this; factory layouts must).
- Render every asset the network marks required; do not alter or crop
  Google-served assets.
- Keep tap targets honest — no layouts that invite accidental clicks.

Full policy: <https://support.google.com/admob/answer/6329638>

## Diagnostics

- On a test device the **native ad validator** overlays the rendered ad and
  reports implementation issues.
- `controller.lastBlockReason` / `ads.onAdBlocked` answer "why isn't it
  showing"; `controller.response` reports which network filled it.
