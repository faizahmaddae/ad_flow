import 'dart:async';

import 'package:ad_flow/src/config/ad_flow_config.dart';
import 'package:ad_flow/src/core/ad_block_reason.dart';
import 'package:ad_flow/src/core/ad_click_event.dart';
import 'package:ad_flow/src/controllers/banner_ad_controller.dart';
import 'package:ad_flow/src/controllers/full_screen_ad_controller_base.dart';
import 'package:ad_flow/src/controllers/interstitial_ad_controller.dart';
import 'package:ad_flow/src/controllers/native_ad_controller.dart';
import 'package:ad_flow/src/controllers/rewarded_interstitial_ad_controller.dart';
import 'package:ad_flow/src/core/ad_flow_error.dart';
import 'package:ad_flow/src/core/ad_load_state.dart';
import 'package:ad_flow/src/core/ad_show_result.dart';
import 'package:ad_flow/src/policy/ad_gate.dart';
import 'package:ad_flow/src/policy/frequency_cap_policy.dart';
import 'package:ad_flow/src/policy/full_screen_ad_coordinator.dart';
import 'package:ad_flow/src/policy/key_value_store.dart';
import 'package:ad_flow/src/policy/retry_policy.dart';
import 'package:ad_flow/src/seam/ad_sdk.dart';
import 'package:ad_flow/src/seam/ad_sdk_types.dart';
import 'package:ad_flow/src/seam/fake_ad_sdk.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/show.dart';

/// A cap policy whose store/clock machinery blows up with a NON-[AdFlowError]
/// — exactly what a corrupt `shared_preferences` backend (PlatformException)
/// does on a real device.
class _ThrowingCaps implements FrequencyCapPolicy {
  @override
  bool allowsNow(String slot) => true;

  bool throwOnCanShow = false;
  bool throwOnRecord = false;

  @override
  Future<bool> canShow(String slot) async {
    if (throwOnCanShow) throw const FormatException('corrupt store');
    return true;
  }

  @override
  Future<void> recordImpression(String slot) async {
    if (throwOnRecord) throw const FormatException('corrupt store');
  }
}

/// A seam whose `load*` calls throw a raw platform-style error rather than the
/// documented [AdFlowError] — models `MissingPluginException` /
/// `PlatformException`, and the plugin's own `canRequestAds()` force-unwrap.
class _ThrowingSdk extends FakeAdSdk {
  @override
  Future<InterstitialHandle> loadInterstitial(
    String adUnitId,
    AdRequestOptions options,
  ) async => throw const FormatException('MissingPluginException');

  @override
  Future<BannerHandle> loadBanner(BannerLoadSpec spec) async =>
      throw const FormatException('MissingPluginException');

  @override
  Future<NativeHandle> loadNative(NativeLoadSpec spec) async =>
      throw const FormatException('MissingPluginException');
}

/// A coordinator whose next [exit] throws, once.
///
/// By default it releases the claim before throwing — the only way the real
/// `exit()` can fail (its clock read and its `visible` notification both run
/// after the depth decrement). With [releaseBeforeThrow] off it throws with
/// the claim still held.
class _ExitThrowsOnceCoordinator extends FullScreenAdCoordinator {
  bool throwOnNextExit = false;
  bool releaseBeforeThrow = true;
  int exitCalls = 0;

  @override
  void exit() {
    exitCalls++;
    final fail = throwOnNextExit;
    throwOnNextExit = false;
    if (!fail || releaseBeforeThrow) super.exit();
    if (fail) throw StateError('coordinator exit failed');
  }
}

/// A cap policy whose answer the test sets.
class _SwitchCaps implements FrequencyCapPolicy {
  @override
  bool allowsNow(String slot) => true;

  bool allow = true;

  @override
  Future<bool> canShow(String slot) async => allow;

  @override
  Future<void> recordImpression(String slot) async {}
}

void main() {
  group('show() never wedges the coordinator on a throwing collaborator', () {
    late FakeAdSdk sdk;
    late FullScreenAdCoordinator coordinator;
    late _ThrowingCaps caps;

    setUp(() {
      sdk = FakeAdSdk()
        ..enforceConsentGate = true
        ..canRequestAdsResult = true;
      coordinator = FullScreenAdCoordinator();
      caps = _ThrowingCaps();
    });
    tearDown(() {
      coordinator.dispose();
      sdk.dispose();
    });

    InterstitialAdController build({bool Function()? gateThrows}) =>
        InterstitialAdController(
          sdk: sdk,
          gate: AdGate(
            canRequestAds: () async {
              if (gateThrows?.call() ?? false) {
                throw const FormatException('channel error');
              }
              return true;
            },
            isEnabled: () => true,
          ),
          caps: caps,
          coordinator: coordinator,
          config: const InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-i'),
          ),
          adUnitId: 'unit-i',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );

    test(
      'a throwing frequency-cap store leaves the coordinator free',
      () async {
        final controller = build();
        await controller.load();
        expect(controller.state.value, isA<AdLoaded>());

        caps.throwOnCanShow = true;
        final shown = await dispatch(controller.show());

        expect(shown, isFalse);
        expect(
          coordinator.isFullScreenAdVisible,
          isFalse,
          reason:
              'a throwing caps check must not leave the coordinator claimed '
              '— otherwise EVERY full-screen format is dead for the session',
        );
        expect(controller.state.value, isNot(isA<AdShowing>()));
        controller.dispose();
      },
    );

    test('a throwing gate leaves the coordinator free', () async {
      var boom = false;
      final controller = build(gateThrows: () => boom);
      await controller.load();
      expect(controller.state.value, isA<AdLoaded>());

      boom = true;
      final shown = await dispatch(controller.show());

      expect(shown, isFalse);
      expect(coordinator.isFullScreenAdVisible, isFalse);
      controller.dispose();
    });

    test('after a throwing show(), a later show() still works', () async {
      final controller = build();
      await controller.load();
      caps.throwOnCanShow = true;
      await dispatch(controller.show());

      caps.throwOnCanShow = false;
      final shown = await dispatch(controller.show());
      expect(
        shown,
        isTrue,
        reason: 'the slot must recover, not stay wedged for the session',
      );
      controller.dispose();
    });
  });

  group('a throwing rollback is retried by the catch, never wedges', () {
    // Each refusal after the claim ends in `return await rejectAndRollBack();`
    // inside the show engine's try (5.3.1, Dart 3.13's
    // unawaited_return_in_try_block). Without the await, a throw from the
    // rollback skipped the catch: show() threw, and the slot was left at
    // AdShowing with its claim flag set. With it, the catch runs the rollback
    // again — safe, because the state write is then a no-op and exit() runs
    // again only because the first call threw.
    late FakeAdSdk sdk;
    late _ExitThrowsOnceCoordinator coordinator;
    late _SwitchCaps caps;
    late bool consented;

    setUp(() {
      sdk = FakeAdSdk()..canRequestAdsResult = true;
      coordinator = _ExitThrowsOnceCoordinator();
      caps = _SwitchCaps();
      consented = true;
    });
    tearDown(() {
      coordinator.dispose();
      sdk.dispose();
    });

    AdGate gate() =>
        AdGate(canRequestAds: () async => consented, isEnabled: () => true);

    Future<InterstitialAdController> warmInterstitial() async {
      final controller = InterstitialAdController(
        sdk: sdk,
        gate: gate(),
        caps: caps,
        coordinator: coordinator,
        config: const InterstitialConfig(
          adUnitId: PlatformAdUnitId(android: 'unit-i'),
        ),
        adUnitId: 'unit-i',
      );
      await controller.load();
      expect(controller.state.value, isA<AdLoaded>());
      return controller;
    }

    Future<RewardedInterstitialAdController> warmRewardedInterstitial(
      Future<bool> Function() intro,
    ) async {
      final controller = RewardedInterstitialAdController(
        sdk: sdk,
        gate: gate(),
        caps: caps,
        coordinator: coordinator,
        config: const RewardedInterstitialConfig(
          adUnitId: PlatformAdUnitId(android: 'unit-ri'),
        ),
        adUnitId: 'unit-ri',
        showIntro: (_) => intro(),
      );
      await controller.load();
      expect(controller.state.value, isA<AdLoaded>());
      return controller;
    }

    /// Shows with one throwing exit() armed: the refusal must come back as a
    /// plain `false`, with one retried rollback, the claim free and the slot
    /// rolled back to AdLoaded.
    Future<void> expectRetriedRollback(
      FullScreenAdControllerBase controller,
      AdBlockReason reason,
    ) async {
      coordinator.throwOnNextExit = true;
      expect(
        await dispatch(controller.show()),
        isFalse,
        reason: 'a refusal, no throw',
      );
      expect(coordinator.exitCalls, 2, reason: 'the catch retries it once');
      expect(coordinator.isFullScreenAdVisible, isFalse);
      expect(
        controller.state.value,
        isA<AdLoaded>(),
        reason: 'rolled back — not left at AdShowing for the session',
      );
      expect(controller.lastBlockReason, reason);
      controller.dispose();
    }

    test('consent withdrawn before the show', () async {
      final controller = await warmInterstitial();
      consented = false;
      await expectRetriedRollback(controller, AdBlockReason.consentNotGranted);
    });

    test('frequency-capped', () async {
      final controller = await warmInterstitial();
      caps.allow = false;
      await expectRetriedRollback(controller, AdBlockReason.frequencyCapped);
    });

    test('user-action pacing', () async {
      final controller = await warmInterstitial();
      controller.recordUserAction(); // 1 of the default 2
      await expectRetriedRollback(controller, AdBlockReason.userActionPacing);
    });

    test('rewarded interstitial: intro skipped', () async {
      final controller = await warmRewardedInterstitial(() async => false);
      await expectRetriedRollback(controller, AdBlockReason.introSkipped);
    });

    test('rewarded interstitial: consent withdrawn during the intro', () async {
      final controller = await warmRewardedInterstitial(() async {
        consented = false;
        return true;
      });
      await expectRetriedRollback(controller, AdBlockReason.consentNotGranted);
    });

    test(
      'a first exit() that kept the claim is released by the retry',
      () async {
        coordinator.releaseBeforeThrow = false;
        final controller = await warmInterstitial();
        caps.allow = false;
        await expectRetriedRollback(controller, AdBlockReason.frequencyCapped);
      },
    );

    test('the retried exit() leaves the coordinator balanced', () async {
      final controller = await warmInterstitial();
      caps.allow = false;
      coordinator.throwOnNextExit = true;
      expect(await dispatch(controller.show()), isFalse);

      // The first exit() released the claim, the retry found nothing left to
      // release: the next ad holds the claim while on screen, and its dismiss
      // frees it.
      caps.allow = true;
      expect(await dispatch(controller.show()), isTrue);
      expect(coordinator.isFullScreenAdVisible, isTrue);
      sdk.interstitials.single.simulateDismissed();
      expect(coordinator.isFullScreenAdVisible, isFalse);
      controller.dispose();
    });
  });

  group('load() contains a non-AdFlowError from the seam', () {
    late _ThrowingSdk sdk;
    late FullScreenAdCoordinator coordinator;
    late StoredFrequencyCapPolicy caps;

    setUp(() {
      sdk = _ThrowingSdk()..canRequestAdsResult = true;
      coordinator = FullScreenAdCoordinator();
      caps = StoredFrequencyCapPolicy(
        store: InMemoryKeyValueStore(),
        slotCaps: const {},
        globalCap: const FrequencyCap(),
      );
    });
    tearDown(() {
      coordinator.dispose();
      sdk.dispose();
    });

    AdGate gate() =>
        AdGate(canRequestAds: sdk.canRequestAds, isEnabled: () => true);

    test('full-screen: lands in AdFailed and retries, not stuck AdLoading', () {
      fakeAsync((async) {
        final controller = InterstitialAdController(
          sdk: sdk,
          gate: gate(),
          caps: caps,
          coordinator: coordinator,
          config: const InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-i'),
          ),
          adUnitId: 'unit-i',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        unawaited(controller.load());
        async.elapse(const Duration(seconds: 1));

        expect(
          controller.state.value,
          isA<AdFailed>(),
          reason:
              'a PlatformException must not leave the slot stuck at '
              'AdLoading forever with no retry armed',
        );
        controller.dispose();
      });
    });

    test('banner: lands in AdFailed and retries, not stuck AdLoading', () {
      fakeAsync((async) {
        final controller = BannerAdController(
          sdk: sdk,
          gate: gate(),
          config: const BannerConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-b'),
          ),
          adUnitId: 'unit-b',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        unawaited(controller.load(width: 320));
        async.elapse(const Duration(seconds: 1));

        expect(controller.state.value, isA<AdFailed>());
        controller.dispose();
      });
    });

    test('native: lands in AdFailed and retries, not stuck AdLoading', () {
      fakeAsync((async) {
        final controller = NativeAdController(
          sdk: sdk,
          gate: gate(),
          config: const NativeConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-n'),
            templateKind: NativeTemplateKind.small,
          ),
          adUnitId: 'unit-n',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        unawaited(controller.load());
        async.elapse(const Duration(seconds: 1));

        expect(controller.state.value, isA<AdFailed>());
        controller.dispose();
      });
    });
  });

  group('load() contains a throwing GATE collaborator', () {
    // The gate's collaborators throw in the wild: the plugin's canRequestAds()
    // force-unwraps a null channel result, and an injected consent gateway can
    // reject through _settleConsent. Before the fix, that throw escaped
    // load() — the gate await sat OUTSIDE the try — pinning the slot at
    // AdLoading (which load()'s own re-entry guard then rejects forever) with
    // no timer armed and an unhandled async error in the app's zone.
    late FakeAdSdk sdk;
    late FullScreenAdCoordinator coordinator;
    late StoredFrequencyCapPolicy caps;
    late bool gateThrows;

    setUp(() {
      sdk = FakeAdSdk()..canRequestAdsResult = true;
      coordinator = FullScreenAdCoordinator();
      caps = StoredFrequencyCapPolicy(
        store: InMemoryKeyValueStore(),
        slotCaps: const {},
        globalCap: const FrequencyCap(),
      );
      gateThrows = true;
    });
    tearDown(() {
      coordinator.dispose();
      sdk.dispose();
    });

    AdGate gate() => AdGate(
      canRequestAds: () async {
        if (gateThrows) throw const FormatException('channel error');
        return true;
      },
      isEnabled: () => true,
    );

    void expectContainedThenRecovers(
      FakeAsync async,
      ValueListenable<AdLoadState> state, {
      required void Function() kickLoad,
    }) {
      kickLoad();
      async.elapse(const Duration(seconds: 1));
      expect(
        state.value,
        isNot(isA<AdLoading>()),
        reason:
            'a throwing gate collaborator must never pin the slot at '
            'AdLoading forever',
      );
      // The throw stops (the channel recovers) — the slot must come back on
      // its own, through the armed recheck/retry timer.
      gateThrows = false;
      async.elapse(const Duration(minutes: 6));
      expect(
        state.value,
        isA<AdLoaded>(),
        reason: 'the slot must recover once the collaborator stops throwing',
      );
    }

    test('full-screen: contained, recovers when the gate heals', () {
      fakeAsync((async) {
        final controller = InterstitialAdController(
          sdk: sdk,
          gate: gate(),
          caps: caps,
          coordinator: coordinator,
          config: const InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-i'),
          ),
          adUnitId: 'unit-i',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        expectContainedThenRecovers(
          async,
          controller.state,
          kickLoad: () => unawaited(controller.load()),
        );
        controller.dispose();
      });
    });

    test('banner: contained, recovers when the gate heals', () {
      fakeAsync((async) {
        final controller = BannerAdController(
          sdk: sdk,
          gate: gate(),
          config: const BannerConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-b'),
          ),
          adUnitId: 'unit-b',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        expectContainedThenRecovers(
          async,
          controller.state,
          kickLoad: () => unawaited(controller.load(width: 320)),
        );
        controller.dispose();
      });
    });

    test('native: contained, recovers when the gate heals', () {
      fakeAsync((async) {
        final controller = NativeAdController(
          sdk: sdk,
          gate: gate(),
          config: const NativeConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-n'),
            templateKind: NativeTemplateKind.small,
          ),
          adUnitId: 'unit-n',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        expectContainedThenRecovers(
          async,
          controller.state,
          kickLoad: () => unawaited(controller.load()),
        );
        controller.dispose();
      });
    });

    test('recheckGate with a throwing gate keeps a LIVE ad (no drop, '
        'no unhandled error)', () {
      fakeAsync((async) {
        gateThrows = false;
        final controller = InterstitialAdController(
          sdk: sdk,
          gate: gate(),
          caps: caps,
          coordinator: coordinator,
          config: const InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-i'),
          ),
          adUnitId: 'unit-i',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        );
        unawaited(controller.load());
        async.elapse(const Duration(seconds: 1));
        expect(controller.state.value, isA<AdLoaded>());

        // A transient channel hiccup during a permission re-check must not
        // destroy the perfectly good warm ad — indeterminate is not "revoked".
        gateThrows = true;
        unawaited(controller.recheckGate());
        async.elapse(const Duration(seconds: 1));
        expect(controller.state.value, isA<AdLoaded>());
        controller.dispose();
      });
    });
  });

  group('a throwing APP callback never corrupts controller state', () {
    late FakeAdSdk sdk;
    late FullScreenAdCoordinator coordinator;
    late StoredFrequencyCapPolicy caps;
    late List<FlutterErrorDetails> reported;
    FlutterExceptionHandler? previousOnError;

    setUp(() {
      sdk = FakeAdSdk()..canRequestAdsResult = true;
      coordinator = FullScreenAdCoordinator();
      caps = StoredFrequencyCapPolicy(
        store: InMemoryKeyValueStore(),
        slotCaps: const {},
        globalCap: const FrequencyCap(),
      );
      reported = [];
      previousOnError = FlutterError.onError;
      FlutterError.onError = reported.add;
    });
    tearDown(() {
      FlutterError.onError = previousOnError;
      coordinator.dispose();
      sdk.dispose();
    });

    test('a throwing onAdBlocked leaves the blocked path intact', () async {
      var enabled = false;
      final controller = InterstitialAdController(
        sdk: sdk,
        gate: AdGate(canRequestAds: () async => true, isEnabled: () => enabled),
        caps: caps,
        coordinator: coordinator,
        config: const InterstitialConfig(
          adUnitId: PlatformAdUnitId(android: 'unit-i'),
        ),
        adUnitId: 'unit-i',
        retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
        onBlocked: (_, _) => throw StateError('app bug'),
      );

      // Must complete normally — the app callback's throw is isolated, the
      // state still lands in AdBlocked and the recheck timer is still armed.
      await controller.load();
      expect(controller.state.value, isA<AdBlocked>());
      expect(controller.lastBlockReason, AdBlockReason.adsDisabled);
      expect(
        reported,
        isNotEmpty,
        reason: 'the isolated throw must still be REPORTED, not swallowed',
      );

      // And show()'s notReady path (also a noteBlocked call site):
      enabled = true;
      final shown = await dispatch(controller.show());
      expect(shown, isFalse);
      controller.dispose();
    });

    test('a throwing onPaid never becomes a zone error or drops state', () {
      fakeAsync((async) {
        final controller = InterstitialAdController(
          sdk: sdk,
          gate: AdGate(canRequestAds: () async => true, isEnabled: () => true),
          caps: caps,
          coordinator: coordinator,
          config: const InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-i'),
          ),
          adUnitId: 'unit-i',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
          onPaid: (_) => throw StateError('analytics bug'),
        );
        unawaited(controller.load());
        async.elapse(const Duration(seconds: 1));
        expect(controller.state.value, isA<AdLoaded>());

        sdk.interstitials.single.simulatePaid(
          const AdPaidEvent(
            adUnitId: 'unit-i',
            valueMicros: 1000,
            currencyCode: 'USD',
            precision: AdRevenuePrecision.estimated,
          ),
        );
        // In fakeAsync an unhandled async error would surface on flush and
        // fail this test — completing cleanly IS the assertion.
        async.flushMicrotasks();
        expect(controller.state.value, isA<AdLoaded>());
        expect(reported, isNotEmpty);
        controller.dispose();
      });
    });

    test('a throwing onClicked never becomes a zone error or breaks the show '
        '(ADR-088)', () {
      fakeAsync((async) {
        final clicks = <AdClickEvent>[];
        final controller = InterstitialAdController(
          sdk: sdk,
          gate: AdGate(canRequestAds: () async => true, isEnabled: () => true),
          caps: caps,
          coordinator: coordinator,
          config: const InterstitialConfig(
            adUnitId: PlatformAdUnitId(android: 'unit-i'),
          ),
          adUnitId: 'unit-i',
          retry: RetryPolicy(const RetryConfig(), random: () => 0.5),
          onClicked: (click) {
            clicks.add(click);
            throw StateError('click guard bug');
          },
        );
        unawaited(controller.load());
        async.elapse(const Duration(seconds: 1));
        AdShowResult? result;
        unawaited(controller.show().then((r) => result = r));
        async.flushMicrotasks();
        expect(controller.state.value, isA<AdShowing>());

        sdk.interstitials.single.simulateClicked();
        async.flushMicrotasks();
        expect(clicks.single.slot, InterstitialAdController.slotName);
        expect(reported, isNotEmpty);
        expect(controller.state.value, isA<AdShowing>());
        expect(coordinator.isFullScreenAdVisible, isTrue);

        sdk.interstitials.single.simulateDismissed();
        async.elapse(const Duration(seconds: 1));
        expect(result?.shown, isTrue);
        expect(coordinator.isFullScreenAdVisible, isFalse);
        expect(controller.state.value, isA<AdLoaded>());
        controller.dispose();
      });
    });
  });
}
