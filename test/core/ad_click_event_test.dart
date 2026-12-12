import 'package:ad_flow/ad_flow.dart';
import 'package:ad_flow/src/core/ad_click_event.dart' show clickEventFor;
import 'package:flutter_test/flutter_test.dart';

/// `AdClickEvent` is a value, and building one never fails on the response
/// read (ADR-088).
void main() {
  test('is a value: equal fields, equal events', () {
    const a = AdClickEvent(
      slot: 'interstitial',
      adUnitId: 'i-a',
      isFullScreen: true,
      adSourceName: 'AdMob Network',
    );
    const b = AdClickEvent(
      slot: 'interstitial',
      adUnitId: 'i-a',
      isFullScreen: true,
      adSourceName: 'AdMob Network',
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(
      a,
      isNot(
        const AdClickEvent(
          slot: 'banner',
          adUnitId: 'i-a',
          isFullScreen: false,
          adSourceName: 'AdMob Network',
        ),
      ),
    );
    expect(a.toString(), 'AdClickEvent(interstitial, i-a, via AdMob Network)');
  });

  test('clickEventFor carries the fill source when the read succeeds', () {
    final event = clickEventFor(
      slot: 'banner',
      adUnitId: 'b-a',
      isFullScreen: false,
      response: () => const AdResponseSummary(adSourceName: 'Partner X'),
    );
    expect(
      event,
      const AdClickEvent(
        slot: 'banner',
        adUnitId: 'b-a',
        isFullScreen: false,
        adSourceName: 'Partner X',
      ),
    );
  });

  test('a response read that throws costs only the source, not the click', () {
    final event = clickEventFor(
      slot: 'app_open',
      adUnitId: 'ao-a',
      isFullScreen: true,
      response: () => throw StateError('broken seam'),
    );
    expect(
      event,
      const AdClickEvent(
        slot: 'app_open',
        adUnitId: 'ao-a',
        isFullScreen: true,
      ),
    );
  });
}
