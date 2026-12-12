import 'package:flutter/foundation.dart';

import '../seam/ad_sdk_types.dart';

/// A click the SDK recorded on an ad that ad_flow serves — what
/// `AdFlow.onAdClicked` receives (5.6, ADR-088).
///
/// The SDK reports every click it records, so one impression can produce
/// several of these. That is the signal a click guard needs: one device
/// clicking the same ads again and again is invalid traffic, which AdMob
/// filters and holds the publisher responsible for.
@immutable
class AdClickEvent {
  /// Creates a click event.
  const AdClickEvent({
    required this.slot,
    required this.adUnitId,
    required this.isFullScreen,
    this.adSourceName,
  });

  /// Which ad_flow slot was clicked, which is also its format:
  /// `'interstitial'`, `'rewarded'`, `'rewarded_interstitial'`, `'app_open'`,
  /// `'banner'` or `'native'` (each controller's `slotName`), as in
  /// `AdPaidEvent.slot`.
  final String slot;

  /// The ad unit the clicked ad came from.
  final String adUnitId;

  /// Whether the clicked ad is full-screen (interstitial, rewarded, rewarded
  /// interstitial or app open) rather than a banner or native ad.
  final bool isFullScreen;

  /// The mediation ad source that served the clicked ad, when the SDK
  /// reported one (`AdResponseSummary.adSourceName`).
  final String? adSourceName;

  @override
  bool operator ==(Object other) =>
      other is AdClickEvent &&
      other.slot == slot &&
      other.adUnitId == adUnitId &&
      other.isFullScreen == isFullScreen &&
      other.adSourceName == adSourceName;

  @override
  int get hashCode => Object.hash(slot, adUnitId, isFullScreen, adSourceName);

  @override
  String toString() =>
      'AdClickEvent($slot, $adUnitId'
      '${adSourceName == null ? '' : ', via $adSourceName'})';
}

/// Builds the click event a controller reports. [response] reads the clicked
/// ad's fill summary; a read that throws costs only [AdClickEvent.adSourceName],
/// never the report (ADR-034: the seam's contract is not a runtime guarantee).
AdClickEvent clickEventFor({
  required String slot,
  required String adUnitId,
  required bool isFullScreen,
  required AdResponseSummary? Function() response,
}) {
  String? adSourceName;
  try {
    adSourceName = response()?.adSourceName;
  } catch (_) {
    // Reported without its source rather than not at all.
  }
  return AdClickEvent(
    slot: slot,
    adUnitId: adUnitId,
    isFullScreen: isFullScreen,
    adSourceName: adSourceName,
  );
}
