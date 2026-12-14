import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../config/ad_flow_config.dart';
import '../controllers/native_ad_controller.dart';
import '../core/ad_block_reason.dart';
import '../core/ad_load_state.dart';
import '../facade/ad_flow.dart';
import 'placement_mint.dart';

/// Drop-in native ad widget.
///
/// Reserves its slot from the first frame — the full width it is given, at
/// the height the ad needs for that width
/// ([NativeAdController.reservedHeightFor]) — and hosts the loaded ad in that
/// same box, so the ad's arrival shifts nothing. Triggers the load and
/// disposes the controller it owns when unmounted.
///
/// Give it a bounded width. Under an unbounded one (a `Row` child without
/// `Expanded`, a horizontal list) there is no width to fill, so the slot lays
/// out zero wide instead of throwing; wrap it in a `SizedBox` with a width, or
/// an `Expanded`, there.
///
/// The recommended usage (3.0) creates and owns the controller internally —
/// the "fresh controller minted inside build()" footgun (ADR-029, a
/// permanently blank ad) is unrepresentable this way:
///
/// ```dart
/// AdFlowNativeAd(adFlow: ads)
/// AdFlowNativeAd(adFlow: ads, config: NativeConfig(...))
/// ```
class AdFlowNativeAd extends StatefulWidget {
  /// Creates a native ad widget.
  ///
  /// Provide exactly one of [adFlow] (the widget creates and owns a
  /// controller — recommended) or [controller] (advanced; set
  /// [ownsController] when this widget should dispose it on unmount).
  /// [config] optionally overrides the global native config and requires
  /// [adFlow].
  const AdFlowNativeAd({
    this.adFlow,
    this.config,
    this.controller,
    this.ownsController = false,
    this.placeholderHeight,
    super.key,
  }) : assert(
         (controller != null) ^ (adFlow != null),
         'Provide exactly one of adFlow or controller.',
       ),
       assert(
         config == null || adFlow != null,
         'config is only used with adFlow.',
       );

  /// The facade to mint this placement's controller from (recommended path).
  ///
  /// Where the slot is not configured for the running platform (no native
  /// config, or no ad unit ID for this platform) the widget renders nothing,
  /// like the nullable full-screen getters, and a debug build prints why
  /// (ADR-085).
  final AdFlow? adFlow;

  /// Per-placement override of the global native config ([adFlow] mode).
  final NativeConfig? config;

  /// An externally created controller (advanced path).
  final NativeAdController? controller;

  /// Whether unmounting disposes [controller] (ignored in [adFlow] mode —
  /// a self-created controller is always owned).
  final bool ownsController;

  /// Height of the slot: reserved from the first frame and kept once the ad
  /// is in. Defaults to the height the ad needs for the slot's width
  /// ([NativeAdController.reservedHeightFor]: Google's template sizes, 100
  /// for factory rendering). The width is always the full width the widget is
  /// given.
  ///
  /// Ignored while ads are disabled ([AdFlow.disableAds]): a Remove-Ads native
  /// ad always collapses to a zero footprint.
  final double? placeholderHeight;

  @override
  State<AdFlowNativeAd> createState() => _AdFlowNativeAdState();
}

class _AdFlowNativeAdState extends State<AdFlowNativeAd> {
  late NativeAdController _controller;
  late bool _ownsController;

  /// The widget-first slot is not configured for this platform: there is no
  /// controller, and the widget renders nothing (ADR-085).
  bool _unconfigured = false;

  @override
  void initState() {
    super.initState();
    _adopt();
  }

  void _adopt() {
    final adFlow = widget.adFlow;
    if (adFlow == null) {
      _controller = widget.controller!;
      _ownsController = widget.ownsController;
      _unconfigured = false;
    } else {
      final minted = mintPlacement(
        () => adFlow.native(widget.config),
        widgetName: 'AdFlowNativeAd',
      );
      _unconfigured = minted == null;
      _ownsController = minted != null;
      if (minted == null) return;
      _controller = minted;
    }
    _controller.load();
  }

  @override
  void didUpdateWidget(AdFlowNativeAd oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Adopt a changed source — the ADR-029 safety net: dispose the old
    // controller if we owned it and start the new one's load ([initState]
    // only ran for the very first source). A stable source is a no-op.
    final sourceChanged = widget.adFlow != null
        ? !identical(oldWidget.adFlow, widget.adFlow) ||
              oldWidget.config != widget.config
        : !identical(oldWidget.controller, widget.controller);
    if (sourceChanged) {
      if (_ownsController) _controller.dispose();
      _adopt();
    }
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // No slot on this platform: no footprint at all.
    if (_unconfigured) return const SizedBox.shrink();
    // Widget-first mode: listen to the facade's Remove-Ads notifier so the ad
    // collapses SYNCHRONOUSLY the instant disableAds() flips it, without waiting
    // for the asynchronous recheckGate(). Advanced controller mode has no
    // notifier, so it relies on the AdBlocked(adsDisabled) state instead.
    final adsEnabled = widget.adFlow?.adsEnabled;
    // Listenable.merge tolerates a null entry, so adsEnabled (absent in
    // advanced controller mode) is passed straight through.
    return ListenableBuilder(
      listenable: Listenable.merge([_controller.state, adsEnabled]),
      builder: (context, _) {
        final state = _controller.state.value;
        // Remove-Ads must reclaim ALL layout space, overriding any explicit
        // placeholderHeight: a disabled native ad has a zero footprint. Either
        // the facade's adsEnabled notifier (widget-first, synchronous) or the
        // AdBlocked(adsDisabled) state (advanced controller mode) triggers it.
        final adsDisabled =
            (adsEnabled != null && !adsEnabled.value) ||
            (state is AdBlocked && state.reason == AdBlockReason.adsDisabled);
        if (adsDisabled) return const SizedBox.shrink();
        final handle = _controller.handle;
        // ONE box in every state: the full width the slot is given, at the
        // height the ad needs for that width (ADR-089). The loaded ad is a
        // platform view, which takes the biggest size its constraints allow,
        // so a placeholder with no width of its own was 0 wide under a loose
        // parent (Center, Align, a centred Column, a padded card) and the slot
        // jumped to full width when the ad came (ADR-074).
        return _NativeSlot(
          heightForWidth: _controller.reservedHeightFor,
          fixedHeight: widget.placeholderHeight,
          // Keyed by handle identity so a handle replacement (reload,
          // adopted controller) remounts the plugin's AdWidget instead of
          // updating it in place — see AdFlowBanner for the full mechanism
          // (the plugin's AdWidget cannot re-point its platform view at a
          // new ad).
          child: state is AdLoaded && handle != null
              ? KeyedSubtree(
                  key: ObjectKey(handle),
                  child: handle.buildWidget(),
                )
              : null,
        );
      },
    );
  }
}

/// The native slot's box: the full width it is given, at the height its ad
/// needs for that width, loading or loaded (ADR-074, ADR-089).
///
/// A render object of its own, deliberately not a LayoutBuilder:
/// - bounded width: it fills it, before and after the load;
/// - unbounded width (a Row child without Expanded, a horizontal list): it
///   takes the least width it is allowed instead of throwing on an infinite
///   one, as AdFlowBanner's placeholder does;
/// - intrinsic sizing keeps working: a LayoutBuilder cannot report intrinsic
///   dimensions and throws under IntrinsicWidth, which is what AlertDialog
///   wraps its content in (a native ad in an exit dialog).
class _NativeSlot extends SingleChildRenderObjectWidget {
  const _NativeSlot({
    required this.heightForWidth,
    required this.fixedHeight,
    super.child,
  });

  final double Function(double width) heightForWidth;
  final double? fixedHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNativeSlot(
    heightForWidth: heightForWidth,
    fixedHeight: fixedHeight,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderNativeSlot renderObject,
  ) {
    renderObject
      ..heightForWidth = heightForWidth
      ..fixedHeight = fixedHeight;
  }
}

class _RenderNativeSlot extends RenderProxyBox {
  _RenderNativeSlot({
    required double Function(double width) heightForWidth,
    required double? fixedHeight,
  }) : _heightForWidth = heightForWidth,
       _fixedHeight = fixedHeight;

  // A method tear-off: the same controller's tear-off compares equal, so a
  // rebuild with an unchanged controller does not relayout.
  double Function(double width) _heightForWidth;
  set heightForWidth(double Function(double width) value) {
    if (value == _heightForWidth) return;
    _heightForWidth = value;
    markNeedsLayout();
  }

  double? _fixedHeight;
  set fixedHeight(double? value) {
    if (value == _fixedHeight) return;
    _fixedHeight = value;
    markNeedsLayout();
  }

  double _heightFor(double width) =>
      _fixedHeight ?? _heightForWidth(width.isFinite ? width : 0);

  Size _sizeFor(BoxConstraints constraints) {
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : constraints.minWidth;
    return constraints.constrain(Size(width, _heightFor(width)));
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _sizeFor(constraints);

  @override
  void performLayout() {
    size = _sizeFor(constraints);
    child?.layout(BoxConstraints.tight(size));
  }

  // Widths stay the child's, as for the SizedBox this replaced: a platform
  // view reports none, so under IntrinsicWidth the slot takes the width the
  // rest of the content asks for. Heights follow the width (IntrinsicHeight,
  // a Row stretched to its tallest child).
  @override
  double computeMinIntrinsicHeight(double width) => _heightFor(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _heightFor(width);
}
