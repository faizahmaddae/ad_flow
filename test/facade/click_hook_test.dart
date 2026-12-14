import 'package:ad_flow/ad_flow.dart';
import 'package:ad_flow/ad_flow_testing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/show.dart';

/// `AdFlow.onAdClicked` (6.1, ADR-088, issue #21): the SDK's click callback
/// reaches the app — once per recorded click, tagged with the slot — so an
/// app can build a guard against invalid clicks. Before 6.1 the full-screen
/// engine received the click and dropped it, and the app had no other way to
/// see it (ad_flow owns the SDK's callbacks).
void main() {
  late FakeAdSdk sdk;
  late List<FlutterErrorDetails> reported;
  FlutterExceptionHandler? previousOnError;

  setUp(() {
    sdk = FakeAdSdk()
      ..enforceConsentGate = true
      ..canRequestAdsResult = true;
    reported = [];
    previousOnError = FlutterError.onError;
    FlutterError.onError = reported.add;
  });
  tearDown(() {
    FlutterError.onError = previousOnError;
    sdk.dispose();
  });

  Future<AdFlow> boot(AdFlowConfig config) async {
    final ads = await AdFlow.initialize(
      config,
      sdk: sdk,
      store: InMemoryKeyValueStore(),
      platform: AdPlatform.android,
      rewardedIntroPresenter: (_) async => true,
    );
    await ads.whenReady;
    await pumpEventQueue();
    return ads;
  }

  final formats = <_Format>[
    _Format(
      slot: InterstitialAdController.slotName,
      config: const AdFlowConfig(
        testMode: false,
        interstitial: InterstitialConfig(
          adUnitId: PlatformAdUnitId(android: 'i-a'),
        ),
      ),
      unit: 'i-a',
      controller: (ads) => ads.interstitial!,
      handles: (sdk) => sdk.interstitials,
    ),
    _Format(
      slot: RewardedAdController.slotName,
      config: const AdFlowConfig(
        testMode: false,
        rewarded: RewardedConfig(adUnitId: PlatformAdUnitId(android: 'r-a')),
      ),
      unit: 'r-a',
      controller: (ads) => ads.rewarded!,
      handles: (sdk) => sdk.rewardeds,
    ),
    _Format(
      slot: RewardedInterstitialAdController.slotName,
      config: const AdFlowConfig(
        testMode: false,
        rewardedInterstitial: RewardedInterstitialConfig(
          adUnitId: PlatformAdUnitId(android: 'ri-a'),
        ),
      ),
      unit: 'ri-a',
      controller: (ads) => ads.rewardedInterstitial!,
      handles: (sdk) => sdk.rewardedInterstitials,
    ),
    _Format(
      slot: AppOpenAdController.slotName,
      config: const AdFlowConfig(
        testMode: false,
        appOpen: AppOpenConfig(adUnitId: PlatformAdUnitId(android: 'ao-a')),
      ),
      unit: 'ao-a',
      controller: (ads) => ads.appOpen!.controller,
      handles: (sdk) => sdk.appOpens,
    ),
  ];

  group('full-screen formats', () {
    for (final format in formats) {
      test('${format.slot}: every click is reported once, with its slot, '
          'unit and source', () async {
        final ads = await boot(format.config);
        final clicks = <AdClickEvent>[];
        ads.onAdClicked = clicks.add;
        final controller = format.controller(ads);
        expect(controller.state.value, isA<AdLoaded>());

        final result = controller.show();
        await pumpEventQueue();
        final ad = format.handles(sdk).single;
        expect(ad.showCalls, 1, reason: 'the ad must be on screen');
        ad.responseSummary = const AdResponseSummary(
          responseId: 'resp-1',
          adSourceName: 'AdMob Network',
        );

        ad
          ..simulateClicked()
          ..simulateClicked()
          ..simulateClicked();
        await pumpEventQueue();

        final expected = AdClickEvent(
          slot: format.slot,
          adUnitId: format.unit,
          isFullScreen: true,
          responseId: 'resp-1',
          adSourceName: 'AdMob Network',
        );
        expect(clicks, [
          expected,
          expected,
          expected,
        ], reason: 'once per click, no more, each tagged with the slot');

        // A click changes nothing else: the show completes on the close and
        // the next ad loads.
        ad.simulateDismissed();
        expect((await result).shown, isTrue);
        await pumpEventQueue();
        expect(controller.state.value, isA<AdLoaded>());
        expect(reported, isEmpty);
        ads.dispose();
      });
    }

    test('each click is credited to the ad on screen when it happened, '
        'across consecutive ads', () async {
      // No caps, so the second interstitial may follow the first at once.
      final ads = await boot(
        const AdFlowConfig(
          testMode: false,
          globalFrequencyCap: FrequencyCap(),
          interstitial: InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'i-a'),
            cap: FrequencyCap(),
          ),
        ),
      );
      final clicks = <AdClickEvent>[];
      ads.onAdClicked = clicks.add;
      final controller = ads.interstitial!;

      final first = controller.show();
      await pumpEventQueue();
      final ad1 = sdk.interstitials.single
        ..responseSummary = const AdResponseSummary(
          responseId: 'resp-1',
          adSourceName: 'Source A',
        );
      ad1.simulateClicked();
      ad1.simulateDismissed();
      expect((await first).shown, isTrue);
      await pumpEventQueue();

      final second = controller.show();
      await pumpEventQueue();
      final ad2 = sdk.interstitials.last
        ..responseSummary = const AdResponseSummary(
          responseId: 'resp-2',
          adSourceName: 'Source B',
        );
      expect(ad2, isNot(same(ad1)));
      ad2
        ..simulateClicked()
        ..simulateClicked();
      ad2.simulateDismissed();
      expect((await second).shown, isTrue);

      expect(clicks.map((c) => (c.responseId, c.adSourceName)), [
        ('resp-1', 'Source A'),
        ('resp-2', 'Source B'),
        ('resp-2', 'Source B'),
      ]);
      ads.dispose();
    });

    test(
      'a click after the dismiss, or after dispose, is not reported',
      () async {
        final ads = await boot(
          const AdFlowConfig(
            testMode: false,
            globalFrequencyCap: FrequencyCap(),
            interstitial: InterstitialConfig(
              adUnitId: PlatformAdUnitId(android: 'i-a'),
              cap: FrequencyCap(),
            ),
          ),
        );
        final clicks = <AdClickEvent>[];
        ads.onAdClicked = clicks.add;
        final controller = ads.interstitial!;

        final first = controller.show();
        await pumpEventQueue();
        final ad1 = sdk.interstitials.single;
        // In the dismiss's own turn, before the handle is torn down.
        ad1
          ..simulateDismissed()
          ..simulateClicked();
        expect((await first).shown, isTrue);
        expect(clicks, isEmpty, reason: 'a click after the dismiss');

        await pumpEventQueue();
        final second = controller.show();
        await pumpEventQueue();
        final ad2 = sdk.interstitials.last;
        expect(ad2, isNot(same(ad1)));
        expect(ad2.showCalls, 1);
        ads.dispose();
        ad2.simulateClicked(); // in dispose's own turn
        expect(clicks, isEmpty, reason: 'a click after dispose');
        // The show was cut short by dispose; its result is not under test.
        second.ignore();
      },
    );

    test('a click with no hook set changes nothing', () async {
      final ads = await boot(formats.first.config);
      final controller = ads.interstitial!;
      final result = controller.show();
      await pumpEventQueue();
      final ad = sdk.interstitials.single;

      ad.simulateClicked();
      await pumpEventQueue();
      expect(controller.state.value, isA<AdShowing>());

      ad.simulateDismissed();
      expect((await result).shown, isTrue);
      expect(reported, isEmpty);
      ads.dispose();
    });

    test('the hook is read at click time, so it can be set while an ad is on '
        'screen', () async {
      final ads = await boot(formats.first.config);
      final shown = await dispatch(ads.interstitial!.show());
      expect(shown, isTrue);

      final clicks = <AdClickEvent>[];
      ads.onAdClicked = clicks.add;
      sdk.interstitials.single.simulateClicked();
      await pumpEventQueue();
      expect(clicks.single.slot, InterstitialAdController.slotName);

      ads.onAdClicked = null;
      sdk.interstitials.single.simulateClicked();
      await pumpEventQueue();
      expect(clicks, hasLength(1));
      sdk.interstitials.single.simulateDismissed();
      ads.dispose();
    });

    test('a throwing hook is isolated: reported, and the show and the next '
        'load go on', () async {
      final ads = await boot(formats.first.config);
      ads.onAdClicked = (_) => throw StateError('click guard bug');
      final controller = ads.interstitial!;
      final result = controller.show();
      await pumpEventQueue();
      final ad = sdk.interstitials.single;

      ad.simulateClicked();
      await pumpEventQueue();
      expect(
        reported.map((r) => r.exception),
        contains(isA<StateError>()),
        reason: 'the throw must be reported, not swallowed',
      );
      expect(controller.state.value, isA<AdShowing>());

      ad.simulateDismissed();
      expect((await result).shown, isTrue);
      await pumpEventQueue();
      expect(controller.state.value, isA<AdLoaded>());
      expect(sdk.interstitials, hasLength(2), reason: 'the next ad loaded');
      ads.dispose();
    });
  });

  group('banner and native ads', () {
    const config = AdFlowConfig(
      testMode: false,
      banner: BannerConfig(adUnitId: PlatformAdUnitId(android: 'b-a')),
      nativeAd: NativeConfig(
        adUnitId: PlatformAdUnitId(android: 'n-a'),
        templateKind: NativeTemplateKind.small,
      ),
    );

    test('a banner click is reported once, tagged banner and not '
        'full-screen; an opened overlay is not a click', () async {
      final ads = await boot(config);
      final clicks = <AdClickEvent>[];
      ads.onAdClicked = clicks.add;
      final banner = ads.banner();
      await banner.load(width: 320);
      final ad = sdk.banners.single
        ..responseSummary = const AdResponseSummary(adSourceName: 'Partner X');

      ad.simulateEvent(ViewAdEvent.opened);
      ad.simulateEvent(ViewAdEvent.impression);
      ad.simulateEvent(ViewAdEvent.closed);
      expect(clicks, isEmpty);

      ad.simulateEvent(ViewAdEvent.clicked);
      expect(clicks, [
        const AdClickEvent(
          slot: BannerAdController.slotName,
          adUnitId: 'b-a',
          isFullScreen: false,
          adSourceName: 'Partner X',
        ),
      ]);
      expect(banner.state.value, isA<AdLoaded>());
      banner.dispose();
      ads.dispose();
    });

    test('a native click is reported once, tagged native and not '
        'full-screen', () async {
      final ads = await boot(config);
      final clicks = <AdClickEvent>[];
      ads.onAdClicked = clicks.add;
      final native = ads.native();
      await native.load();

      sdk.natives.single
        ..responseSummary = const AdResponseSummary(
          responseId: 'resp-n',
          adSourceName: 'Partner N',
        )
        ..simulateEvent(ViewAdEvent.opened)
        ..simulateEvent(ViewAdEvent.clicked);
      expect(clicks, [
        const AdClickEvent(
          slot: NativeAdController.slotName,
          adUnitId: 'n-a',
          isFullScreen: false,
          responseId: 'resp-n',
          adSourceName: 'Partner N',
        ),
      ]);
      expect(native.state.value, isA<AdLoaded>());
      native.dispose();
      ads.dispose();
    });

    test('a throwing hook leaves a banner mounted', () async {
      final ads = await boot(config);
      ads.onAdClicked = (_) => throw StateError('click guard bug');
      final banner = ads.banner();
      await banner.load(width: 320);

      sdk.banners.single.simulateEvent(ViewAdEvent.clicked);
      expect(reported.map((r) => r.exception), contains(isA<StateError>()));
      expect(banner.state.value, isA<AdLoaded>());
      expect(sdk.banners.single.disposed, isFalse);
      banner.dispose();
      ads.dispose();
    });

    test('a throwing hook leaves a native ad mounted', () async {
      final ads = await boot(config);
      ads.onAdClicked = (_) => throw StateError('click guard bug');
      final native = ads.native();
      await native.load();

      sdk.natives.single.simulateEvent(ViewAdEvent.clicked);
      expect(reported.map((r) => r.exception), contains(isA<StateError>()));
      expect(native.state.value, isA<AdLoaded>());
      expect(sdk.natives.single.disposed, isFalse);
      native.dispose();
      ads.dispose();
    });
  });
}

class _Format {
  const _Format({
    required this.slot,
    required this.config,
    required this.unit,
    required this.controller,
    required this.handles,
  });

  final String slot;
  final AdFlowConfig config;
  final String unit;
  final FullScreenAdControllerBase Function(AdFlow ads) controller;
  final List<FakeFullScreenAdHandle> Function(FakeAdSdk sdk) handles;
}
