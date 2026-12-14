import 'package:flutter/foundation.dart';

import '../seam/ad_sdk_types.dart';

/// A click the SDK recorded on an ad that ad_flow serves — what
/// `AdFlow.onAdClicked` receives (5.6, ADR-088).
///
/// The SDK reports each click it records, and a repeat click on the same ad
/// is reported again (checked on iOS and Android with Google's test ads), so
/// one ad can produce several of these; [responseId] tells which clicks hit
/// the same ad. One device clicking the same ads again and again is invalid
/// traffic, which AdMob filters and holds the publisher responsible for.
///
/// A `final class`, so fields can be added without breaking anyone; apps
/// construct it (in tests) but never implement or extend it. Not to be
/// confused with the seam's raw click signals it is built from:
/// `AdClickedEvent` (full-screen ads) and `ViewAdEvent.clicked` (banner and
/// native ads).
@immutable
final class AdClickEvent {
  /// Creates a click event.
  const AdClickEvent({
    required this.slot,
    required this.adUnitId,
    required this.isFullScreen,
    this.responseId,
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

  /// The SDK's ID for the ad response that was clicked
  /// (`AdResponseSummary.responseId`), when the SDK reported one: clicks with
  /// the same ID hit the same ad. A banner refreshed by AdMob gets a new one.
  final String? responseId;

  /// The mediation ad source that served the clicked ad, when the SDK
  /// reported one (`AdResponseSummary.adSourceName`).
  final String? adSourceName;

  @override
  bool operator ==(Object other) =>
      other is AdClickEvent &&
      other.slot == slot &&
      other.adUnitId == adUnitId &&
      other.isFullScreen == isFullScreen &&
      other.responseId == responseId &&
      other.adSourceName == adSourceName;

  @override
  int get hashCode =>
      Object.hash(slot, adUnitId, isFullScreen, responseId, adSourceName);

  @override
  String toString() =>
      'AdClickEvent($slot, $adUnitId'
      '${responseId == null ? '' : ', response $responseId'}'
      '${adSourceName == null ? '' : ', via $adSourceName'})';
}

/// Builds the click event a controller reports. [response] reads the clicked
/// ad's fill summary; a read that throws costs only [AdClickEvent.responseId]
/// and [AdClickEvent.adSourceName], never the report (ADR-034: the seam's
/// contract is not a runtime guarantee).
AdClickEvent clickEventFor({
  required String slot,
  required String adUnitId,
  required bool isFullScreen,
  required AdResponseSummary? Function() response,
}) {
  AdResponseSummary? summary;
  try {
    summary = response();
  } catch (_) {
    // Reported without the fill details rather than not at all.
  }
  return AdClickEvent(
    slot: slot,
    adUnitId: adUnitId,
    isFullScreen: isFullScreen,
    responseId: summary?.responseId,
    adSourceName: summary?.adSourceName,
  );
}
