import 'dart:async';

import 'package:ad_flow/src/config/ad_flow_config.dart';
import 'package:ad_flow/src/config/ad_platform.dart';
import 'package:ad_flow/src/controllers/native_ad_controller.dart';
import 'package:ad_flow/src/core/ad_block_reason.dart';
import 'package:ad_flow/src/core/ad_flow_error.dart';
import 'package:ad_flow/src/core/ad_load_state.dart';
import 'package:ad_flow/src/policy/ad_gate.dart';
import 'package:ad_flow/src/policy/full_screen_ad_coordinator.dart';
import 'package:ad_flow/src/policy/retry_policy.dart';
import 'package:ad_flow/src/seam/ad_sdk_types.dart';
import 'package:ad_flow/src/seam/fake_ad_sdk.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeAdSdk sdk;
  late FullScreenAdCoordinator coordinator;
  late bool consented;

  setUp(() {
    sdk = FakeAdSdk();
    sdk.enforceConsentGate = true;
    sdk.canRequestAdsResult = true;
    consented = true;
    coordinator = FullScreenAdCoordinator();
  });
  tearDown(() {
    coordinator.dispose();
    sdk.dispose();
  });

  NativeAdController controller({
    NativeConfig? config,
    RetryConfig retryConfig = const RetryConfig(),
    AdPlatform? platform,
  }) => NativeAdController(
    sdk: sdk,
    gate: AdGate(
      canRequestAds: () async => consented && sdk.canRequestAdsResult,
      isEnabled: () => true,
    ),
    config:
        config ??
        const NativeConfig(
          adUnitId: PlatformAdUnitId(android: 'unit-n'),
          templateKind: NativeTemplateKind.medium,
        ),
    adUnitId: 'unit-n',
    retry: RetryPolicy(retryConfig, random: () => 0.5),
    platform: platform,
  );

  test('no load while consent is closed (invariant 1)', () async {
    consented = false;
    sdk.canRequestAdsResult = false;
    final c = controller();
    await c.load();
    expect(sdk.loadLog, isEmpty);
    expect(c.state.value, const AdBlocked(AdBlockReason.consentNotGranted));
    c.dispose();
  });

  test('template path passes the template kind through the spec', () async {
    final c = controller();
    await c.load();
    expect(c.state.value, const AdLoaded());
    expect(c.handle, same(sdk.natives.single));
    expect(sdk.nativeSpecs.single.templateKind, NativeTemplateKind.medium);
    expect(sdk.nativeSpecs.single.factoryId, isNull);
    c.dispose();
  });

  test('factory path passes factoryId and extras through the spec', () async {
    final c = controller(
      config: const NativeConfig(
        adUnitId: PlatformAdUnitId(android: 'unit-n'),
        factoryId: 'newsFeedTile',
        factoryExtras: {'accent': 'blue'},
      ),
    );
    await c.load();
    expect(sdk.nativeSpecs.single.factoryId, 'newsFeedTile');
    expect(sdk.nativeSpecs.single.factoryExtras, {'accent': 'blue'});
    expect(sdk.nativeSpecs.single.templateKind, isNull);
    c.dispose();
  });

  test('reservedHeight follows the rendering path', () {
    // The medium template on the default test platform (Android): 350.
    expect(controller().reservedHeight, 350);
    // The small one there: a quarter of 320.
    expect(
      controller(
        config: const NativeConfig(
          adUnitId: PlatformAdUnitId(android: 'unit-n'),
          templateKind: NativeTemplateKind.small,
        ),
      ).reservedHeight,
      80,
    );
    expect(
      controller(
        config: const NativeConfig(
          adUnitId: PlatformAdUnitId(android: 'unit-n'),
          factoryId: 'f',
        ),
      ).reservedHeight,
      100,
    );
  });

  group("reservedHeightFor: the height Google's templates need (ADR-089)", () {
    const small = NativeConfig(
      adUnitId: PlatformAdUnitId(android: 'unit-n'),
      templateKind: NativeTemplateKind.small,
    );
    const factory = NativeConfig(
      adUnitId: PlatformAdUnitId(android: 'unit-n'),
      factoryId: 'f',
    );
    // Google's iOS small template: 10 + (18 + 5 + 19) + 10 + 42 / 1.3 + 10.
    const iosSmall = 10 + 42 + 10 + 42 / 1.3 + 10;

    test('Android medium: a fixed 350 at any width — its NativeAdView is '
        '350 dp, so 320 cut off the call-to-action button', () {
      final c = controller(platform: AdPlatform.android);
      for (final width in [0.0, 320.0, 379.4, 600.0, 903.0]) {
        expect(c.reservedHeightFor(width), 350, reason: 'width $width');
      }
      expect(c.reservedHeight, 350);
    });

    test('iOS medium: a 16:9 media view of the width plus 181 below it', () {
      final c = controller(platform: AdPlatform.ios);
      expect(c.reservedHeightFor(320), 320 * 9 / 16 + 181); // 361
      expect(c.reservedHeightFor(400), 400 * 9 / 16 + 181); // 406
      expect(c.reservedHeightFor(903), 903 * 9 / 16 + 181);
      expect(c.reservedHeightFor(0), 181);
      expect(c.reservedHeightFor(double.infinity), 181);
      expect(c.reservedHeight, c.reservedHeightFor(320));
    });

    test('no platform given: the running one; a platform ad_flow does not '
        'serve gets Android geometry instead of a throw', () {
      // Tests run as Android.
      expect(controller().reservedHeightFor(400), 350);
      expect(controller(config: small).reservedHeightFor(400), 100);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        expect(controller().reservedHeightFor(400), 400 * 9 / 16 + 181);
        expect(controller(config: small).reservedHeightFor(400), iosSmall);
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        expect(controller().reservedHeightFor(400), 350);
        expect(controller().reservedHeight, 350);
        expect(controller(config: small).reservedHeightFor(400), 100);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('Android small: a quarter of the width — its template is a 4:1 box, '
        'so the old 90 cut off its button on a wide screen', () {
      final c = controller(config: small, platform: AdPlatform.android);
      // 379.43 and 891.43: the probe slots measured on device (ADR-090).
      for (final width in [320.0, 360.0, 379.43, 600.0, 891.43]) {
        expect(c.reservedHeightFor(width), width / 4, reason: 'width $width');
      }
      expect(c.reservedHeightFor(360), 90);
      expect(c.reservedHeightFor(0), 0);
      expect(c.reservedHeightFor(double.infinity), 0);
      expect(c.reservedHeight, 80);
    });

    test(
      'iOS small: the same height at any width — the template sizes '
      'itself from its text and button, a wider slot only moves the icon',
      () {
        final c = controller(config: small, platform: AdPlatform.ios);
        // 434 and 919: the iPhone Duo's two screens, measured (ADR-090).
        for (final width in [
          0.0,
          320.0,
          400.0,
          434.0,
          919.0,
          double.infinity,
        ]) {
          expect(c.reservedHeightFor(width), iosSmall, reason: 'width $width');
        }
        expect(c.reservedHeight, iosSmall);
      },
    );

    test('factory rendering does not depend on the width or the platform', () {
      for (final platform in AdPlatform.values) {
        for (final width in [0.0, 320.0, 903.0, double.infinity]) {
          expect(
            controller(
              config: factory,
              platform: platform,
            ).reservedHeightFor(width),
            100,
          );
        }
      }
    });
  });

  test('reload disposes the old ad and loads a fresh one', () async {
    final c = controller();
    await c.load();
    final first = sdk.natives.single;

    await c.reload();

    expect(first.disposed, isTrue);
    expect(sdk.natives, hasLength(2));
    expect(c.state.value, const AdLoaded());
    c.dispose();
  });

  test('failure retries with backoff then cooldown re-arms', () {
    fakeAsync((async) {
      sdk.alwaysLoadError = const AdFlowError(
        AdFlowErrorKind.loadFailed,
        'no fill',
      );
      final c = controller(
        retryConfig: const RetryConfig(
          maxAttempts: 1,
          cooldown: Duration(minutes: 5),
        ),
      );
      c.load();
      async.flushMicrotasks();
      expect(c.state.value, isA<AdFailed>());

      sdk.alwaysLoadError = null;
      async.elapse(const Duration(minutes: 5));
      expect(c.state.value, const AdLoaded());
      c.dispose();
    });
  });

  test('a stale retry timer does not stomp a since-recovered AdLoaded state '
      '(review finding #3)', () {
    fakeAsync((async) {
      sdk.alwaysLoadError = const AdFlowError(
        AdFlowErrorKind.loadFailed,
        'no fill',
      );
      final c = controller(
        retryConfig: const RetryConfig(
          maxAttempts: 1,
          cooldown: Duration(minutes: 5),
        ),
      );

      // Load #1 fails; a cooldown-timer retry is armed for 5 min.
      c.load();
      async.flushMicrotasks();
      expect(c.state.value, isA<AdFailed>());

      // A direct load() call (e.g. a UI "retry" action) succeeds
      // independently of that timer. Deliberately NOT reload(), which
      // cancels _timer itself as a side effect and would defuse the
      // very race this test is proving is otherwise unguarded.
      sdk.alwaysLoadError = null;
      c.load();
      async.flushMicrotasks();
      expect(c.state.value, const AdLoaded());
      final loaded = sdk.natives.single;

      // The stale timer fires now, while the recovered ad is loaded.
      // Before the fix this stomped state to AdIdle and triggered a
      // second, unrelated load — leaking the first ad's handle.
      async.elapse(const Duration(minutes: 5));

      expect(c.state.value, const AdLoaded());
      expect(sdk.natives, hasLength(1)); // no second, stray load
      expect(loaded.disposed, isFalse);
      expect(c.handle, same(loaded));

      c.dispose();
    });
  });

  test('reload() while a load is already in flight does not double-load '
      '(review finding #4)', () {
    fakeAsync((async) {
      sdk.loadHold = Completer<void>();
      final c = controller();

      c.load(); // load #1: reaches the SDK call and suspends there
      async.flushMicrotasks();
      expect(c.state.value, const AdLoading());
      expect(sdk.natives, isEmpty); // still in flight, no handle yet

      // reload() arrives while load #1 is still pending. Before the fix
      // this reset state to AdIdle, defeating load()'s synchronous
      // AdLoading re-entry guard (ADR-024) and letting a second,
      // concurrent loadNative() call start.
      c.reload();
      async.flushMicrotasks();

      sdk.loadHold!.complete();
      async.flushMicrotasks();

      expect(sdk.natives, hasLength(1)); // exactly one SDK call, not two
      expect(c.state.value, const AdLoaded());
      expect(c.handle, same(sdk.natives.single));

      c.dispose();
    });
  });

  test('forwards paid events', () async {
    final paid = <AdPaidEvent>[];
    final c = NativeAdController(
      sdk: sdk,
      gate: AdGate(canRequestAds: sdk.canRequestAds, isEnabled: () => true),
      config: const NativeConfig(
        adUnitId: PlatformAdUnitId(android: 'unit-n'),
        templateKind: NativeTemplateKind.small,
      ),
      adUnitId: 'unit-n',
      onPaid: paid.add,
    );
    await c.load();

    const event = AdPaidEvent(
      adUnitId: 'unit-n',
      valueMicros: 2500,
      currencyCode: 'USD',
      precision: AdRevenuePrecision.estimated,
    );
    sdk.natives.single.simulatePaid(event);
    // Tagged with the slot so one onPaidEvent listener can log per-format
    // revenue (2026-07 audit).
    expect(paid, [event.taggedWithSlot(NativeAdController.slotName)]);
    c.dispose();
  });

  test('dispose cancels retries and disposes the handle', () {
    fakeAsync((async) {
      final c = controller();
      c.load();
      async.flushMicrotasks();
      final handle = sdk.natives.single;

      c.dispose();
      expect(handle.disposed, isTrue);
      async.elapse(const Duration(hours: 1));
      expect(sdk.natives, hasLength(1));
    });
  });
}
