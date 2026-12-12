import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/ad_flow_config.dart';
import '../core/ad_block_reason.dart';
import '../core/ad_click_event.dart';
import '../core/ad_controller.dart';
import '../core/ad_flow_error.dart';
import '../core/ad_load_state.dart';
import '../core/ad_show_result.dart';
import '../core/callback_guard.dart';
import '../core/load_watchdog.dart';
import '../policy/ad_gate.dart';
import '../policy/frequency_cap_policy.dart';
import '../policy/full_screen_ad_coordinator.dart';
import '../policy/retry_policy.dart';
import '../seam/ad_sdk.dart';
import '../seam/ad_sdk_types.dart';

/// Shared engine for all full-screen formats (interstitial, rewarded,
/// rewarded interstitial, app open).
///
/// Encodes the invariants once:
/// - consent/enabled gate before every load (invariant 1);
/// - retry with backoff, then cooldown, then auto re-arm (ADR-008);
/// - single-use handles: dispose on dismiss/fail and reload immediately so
///   one ad is always warm (invariant 7, ADR-011);
/// - `FullScreenAdCoordinator` entered on show and exited on dismiss/fail,
///   so no two full-screen ads ever overlap;
/// - impressions recorded in the frequency caps when the ad shows.
abstract class FullScreenAdControllerBase implements FullScreenAdController {
  /// Wires the shared engine. [slot] names this format for the gate/caps
  /// (e.g. `'interstitial'`). [adUnitId] is already platform-resolved.
  /// [onClicked] receives every click the SDK records on this slot's ads
  /// (ADR-088).
  FullScreenAdControllerBase({
    required AdSdk sdk,
    required AdGate gate,
    required FrequencyCapPolicy caps,
    required FullScreenAdCoordinator coordinator,
    required this.slot,
    required this.adUnitId,
    Duration? maxAdAge,
    RetryPolicy? retry,
    void Function(AdPaidEvent event)? onPaid,
    void Function(AdClickEvent event)? onClicked,
    void Function(String slot, AdBlockReason reason)? onBlocked,
    DateTime Function()? now,
  }) : _sdk = sdk,
       _gate = gate,
       _caps = caps,
       _coordinator = coordinator,
       _maxAdAge = maxAdAge,
       _retry = retry ?? RetryPolicy(const RetryConfig()),
       _onPaid = onPaid,
       _onClicked = onClicked,
       _onBlocked = onBlocked,
       _now = now ?? DateTime.now;

  /// The gate/cap slot name of this format.
  final String slot;

  /// The platform-resolved ad unit ID this controller loads.
  final String adUnitId;

  final AdSdk _sdk;

  /// The seam, for subclasses' [loadHandle] implementations.
  @protected
  AdSdk get sdk => _sdk;

  final AdGate _gate;
  final FrequencyCapPolicy _caps;
  final FullScreenAdCoordinator _coordinator;
  final Duration? _maxAdAge;
  final RetryPolicy _retry;
  final void Function(AdPaidEvent event)? _onPaid;
  final void Function(AdClickEvent event)? _onClicked;
  final void Function(String slot, AdBlockReason reason)? _onBlocked;
  final DateTime Function() _now;
  DateTime? _loadedAt;

  AdBlockReason? _lastBlockReason;

  /// Why this slot last refused to load or show, or null if nothing is
  /// blocking it (ADR-045). A gate-blocked load reports [AdIdle], which is also
  /// what "not requested yet" looks like — this is what tells them apart, and
  /// it is the only way an app can learn that (say) a rewarded show was refused
  /// by a frequency cap rather than by a missing ad.
  AdBlockReason? get lastBlockReason => _lastBlockReason;

  /// Records a refusal and notifies `AdFlow.onAdBlocked`.
  ///
  /// The app callback is ISOLATED: it fires from inside load/show
  /// transitions, so a throw from it used to corrupt the very transition
  /// that reported the refusal (4.0 audit).
  @protected
  void noteBlocked(AdBlockReason reason) {
    _lastBlockReason = reason;
    final onBlocked = _onBlocked;
    if (onBlocked != null) {
      guardedCallback(() => onBlocked(slot, reason), debugName: 'onAdBlocked');
    }
  }

  final ValueNotifier<AdLoadState> _state = ValueNotifier(const AdIdle());
  FullScreenAdHandle? _handle;
  StreamSubscription<FullScreenAdEvent>? _contentSub;
  StreamSubscription<AdPaidEvent>? _paidSub;
  Timer? _timer;
  int _attempts = 0;
  int _gateAttempts = 0;
  bool _enteredCoordinator = false;

  /// The consent generation the warm ad was REQUESTED under (release gate #2).
  /// A consent mutation bumps `AdGate.consentGeneration`; when it no longer
  /// matches, the warm ad carries a stale consent state and is
  /// dropped-and-reloaded — on load completion (the mid-load window) and on
  /// `recheckGate` (the already-warm case). One internal mechanism, no public
  /// surface.
  int _loadedGeneration = 0;

  /// The ad reached the screen (AdShowedEvent) but has not been dismissed yet,
  /// so its impression is not recorded yet (ADR-040).
  bool _impressionPending = false;
  bool _disposed = false;

  /// Once retired, this controller stops maintaining inventory: [load] is inert
  /// and the autonomous reloads (dismiss, expiry, retry) become no-ops. Used by
  /// the app-open manager for a launch-only slot after its single launch, so it does
  /// not keep requesting an ad that can never be shown again this process
  /// (5.1). Distinct from [dispose]: the controller stays alive and observable.
  bool _retired = false;

  /// The seam load call for this format.
  @protected
  Future<FullScreenAdHandle> loadHandle();

  /// Extra per-format show precondition (e.g. interstitial user-action
  /// pacing). Runs after the gate allows.
  @protected
  bool canShowExtra() => true;

  /// Hook invoked right after a show is dispatched.
  @protected
  void onShown() {}

  /// Drops the current handle (without showing it) and preloads a fresh
  /// one — for a warm ad that must not be shown: expired, requested under a
  /// or stale consent generation.
  ///
  /// A no-op while a load is already in flight (same reasoning as review
  /// finding #4 on `NativeAdController.reload()`): that load is already the
  /// replacement. It deliberately runs while the slot is [AdShowing]: the
  /// show engine calls it, claim already released, for an ad it refused to
  /// dispatch (ADR-075) — bailing there would strand the slot at AdShowing.
  @protected
  void discardCurrentAd() {
    if (_disposed || _state.value is AdLoading) return;
    _dropHandle();
    _state.value = const AdIdle();
    unawaited(load());
  }

  /// Retires this controller's inventory: cancels the timer, drops a warm
  /// (not-showing) handle, and makes [load] and every autonomous reload
  /// (dismiss/expiry/retry) a no-op for the rest of the process. A currently
  /// SHOWING ad finishes on screen — its dismiss cleans up but does not reload,
  /// because [load] is now inert. Idempotent; safe after [dispose].
  ///
  /// Used by the app-open manager for a launch-only slot after the single launch
  /// (such an ad is never shown again this process). Not a general lifecycle
  /// control — exposed publicly only via `AppOpenAdController.retire`.
  @protected
  void retireInventory() {
    if (_disposed || _retired) return;
    _retired = true;
    _timer?.cancel();
    _timer = null;
    if (_state.value is! AdShowing) {
      _dropHandle();
      _state.value = const AdIdle();
    }
  }

  @override
  ValueListenable<AdLoadState> get state => _state;

  /// Whether a loaded ad is warm and ready to show.
  bool get isReady => _state.value is AdLoaded && _handle != null;

  /// Whether [show] would show an ad right now: one is warm and unexpired, ads
  /// are enabled, no other full-screen ad is on screen, and the frequency caps
  /// and pacing allow it (6.0).
  ///
  /// A synchronous HINT for UI — enable a "Watch ad" button, or decide whether
  /// to pause at a natural break for an interstitial. It replaces mirroring
  /// the caps in app code. [show] re-checks everything (including live
  /// consent) and remains the only authority.
  ///
  /// A warm ad found expired here is replaced (in a microtask): the expiry
  /// timer runs on a clock that stops while the device sleeps, and an app that
  /// only calls [show] when this is true would otherwise never trigger the
  /// replacement [show] performs.
  @override
  bool get canShow {
    if (_disposed || !isReady) return false;
    if (isExpired) {
      scheduleMicrotask(_replaceIfExpired);
      return false;
    }
    return _gate.isEnabled &&
        !_coordinator.isFullScreenAdVisible &&
        _caps.allowsNow(slot) &&
        canShowExtra();
  }

  /// Drops a warm ad that has outlived its maximum age and loads a fresh one.
  void _replaceIfExpired() {
    if (_disposed || _state.value is! AdLoaded || !isExpired) return;
    noteBlocked(AdBlockReason.expired);
    discardCurrentAd();
  }

  /// Which network filled the warm ad (mediation observability), or null
  /// when nothing is loaded / the SDK reported nothing.
  AdResponseSummary? get response => _handle?.response;

  /// Whether the warm ad has outlived its maximum age and must not be shown.
  ///
  /// Google documents full-screen ads as expiring after ~1 hour (4 hours for
  /// app-open): a stale ad may fail to display, or display but not count.
  /// [show] discards-and-reloads an expired ad instead of showing it, and an
  /// expiry timer proactively replaces one that goes stale while warm
  /// (2026-07 audit; generalizes what app-open always did).
  bool get isExpired {
    final loadedAt = _loadedAt;
    final maxAdAge = _maxAdAge;
    if (loadedAt == null || maxAdAge == null) return false;
    return _now().difference(loadedAt) >= maxAdAge;
  }

  /// Arms the proactive expiry replacement for the ad just loaded.
  ///
  /// Uses the shared single-slot [_timer]: while `AdLoaded` no retry or
  /// gate-recheck timer can be pending, and any transition out of `AdLoaded`
  /// re-arms [_timer] through its own path. Best-effort — timers do not fire
  /// while the app is suspended, so [show]'s own [isExpired] check remains
  /// the guarantee.
  void _scheduleExpiry() {
    final maxAdAge = _maxAdAge;
    final loadedAt = _loadedAt;
    if (maxAdAge == null || loadedAt == null) return;
    // The REMAINING age, so a show that held the slot (a long rewarded intro)
    // can re-arm it on rollback.
    final remaining = maxAdAge - _now().difference(loadedAt);
    _timer?.cancel();
    _timer = Timer(
      remaining.isNegative ? Duration.zero : remaining,
      _replaceIfExpired,
    );
  }

  @override
  Future<void> load() async {
    if (_disposed || _retired) return;
    if (_state.value is AdLoading ||
        _state.value is AdLoaded ||
        _state.value is AdShowing) {
      return;
    }
    // Set Loading synchronously, before any await, so a concurrent load()
    // call sees it immediately and bails instead of racing to a second
    // in-flight loadHandle() call (each would overwrite _handle, leaking
    // the loser's ad).
    _state.value = const AdLoading();

    // ONE try around the whole async body — the gate await included. The gate
    // itself no longer throws, but the rule stands regardless of collaborator
    // promises: from the moment AdLoading is written, ANY escape path that is
    // not a state write + timer arm leaves the slot wedged forever (4.0
    // audit; the gate await used to sit outside this try).
    try {
      final blocked = await _gate.loadBlockReason(slot);
      if (_disposed || _retired) return;
      if (blocked != null) {
        noteBlocked(blocked);
        // A refused load is a STATE, not a side channel (3.0): consent still
        // pending, Remove-Ads on and "nothing requested yet" used to be
        // indistinguishable AdIdle.
        _state.value = AdBlocked(blocked);
        _scheduleGateRecheck();
        return;
      }

      // Capture the consent generation this request is dispatched under, to
      // detect a consent mutation that lands WHILE the request is in flight
      // (release gate #2 — the mid-load window): the gate already passed, so
      // it is dropped-and-reloaded on completion below rather than by
      // recheckGate (which handles only the already-warm case).
      final requestGeneration = _gate.consentGeneration;

      // Watchdog: the plugin has no load timeout of its own — a callback that
      // never arrives must fail this attempt (and dispose its late handle if
      // one ever shows up) instead of pinning the slot at AdLoading (I-C).
      final handle = await watchAdLoad(
        pending: loadHandle(),
        timeout: _retry.loadTimeout,
        disposeLate: (late) => late.dispose(),
        slot: slot,
      );
      if (_disposed || _retired) {
        safeUnawaited(handle.dispose(), debugName: 'handle');
        return;
      }
      if (_gate.consentGeneration != requestGeneration) {
        // Consent mutated while this ad was in flight — it was requested under
        // the OLD consent. Drop it unshown and reload through the fresh gate,
        // so it never records a stale-consent impression.
        safeUnawaited(handle.dispose(), debugName: 'handle');
        _state.value = const AdIdle();
        unawaited(load());
        return;
      }
      if (!_gate.isEnabled) {
        // disableAds() / graph-dispose landed WHILE this ad was in flight: the
        // gate passed at request time, but ads are no longer enabled.
        // recheckGate cannot drop an AdLoading controller, so drop the
        // freshly-loaded handle HERE — synchronously, in the same turn as the
        // AdLoaded write below — so no warm full-screen inventory is ever
        // retained (or externally reported ready) under Remove-Ads (5.1.2
        // in-flight-load race). enableAds() re-warms via the gate recheck. A
        // pure bool read: no transient internalError can wrongly drop good
        // inventory (consent-staleness is the generation check above).
        safeUnawaited(handle.dispose(), debugName: 'handle');
        noteBlocked(AdBlockReason.adsDisabled);
        _state.value = const AdBlocked(AdBlockReason.adsDisabled);
        _scheduleGateRecheck();
        return;
      }
      _handle = handle;
      _contentSub = handle.contentEvents.listen(_onContentEvent);
      _paidSub = handle.paidEvents.listen(_dispatchPaid);
      _loadedAt = _now();
      _loadedGeneration = requestGeneration;
      _attempts = 0;
      _gateAttempts = 0;
      _lastBlockReason = null;
      _state.value = const AdLoaded();
      _scheduleExpiry();
    } catch (e) {
      // Catch EVERYTHING, not just AdFlowError. The seam's contract says it
      // throws AdFlowError, but a real platform channel violates that freely:
      // MissingPluginException, PlatformException, or the plugin's own
      // canRequestAds() force-unwrapping a null channel result. Before this,
      // such a throw escaped `on AdFlowError`, left the controller pinned at
      // AdLoading (which load()'s own re-entry guard then rejects forever) and
      // armed no retry — one platform hiccup killed the slot for the session.
      if (_disposed) return;
      _state.value = AdFailed(asAdFlowError(e, AdFlowErrorKind.loadFailed));
      _scheduleRetry();
    }
  }

  @override
  Future<void> recheckGate() async {
    if (_disposed) return;
    final state = _state.value;
    if (state is AdLoaded) {
      // A warm ad requested under a now-stale consent generation
      // (consent/privacy changed but ads are still permitted, so the
      // permission check below would pass) must be dropped and reloaded under
      // the fresh gate, or it would show a stale-consent impression (release
      // gate #2). This is the already-warm counterpart of the mid-load check
      // in load(); one internal mechanism.
      if (_loadedGeneration != _gate.consentGeneration) {
        discardCurrentAd();
        return;
      }
      // Cheap current checks only (enabled + live canRequestAds) — the warm
      // ad already passed the full load gate; this asks "is it STILL
      // permitted?" (Remove-Ads bought, consent withdrawn, graph disposed).
      final blocked = await _gate.showBlockReason(slot);
      if (_disposed || blocked == null) return;
      // Indeterminate is not "revoked": a transient channel hiccup while
      // re-checking permission must never destroy the perfectly good warm ad
      // (4.0 audit). Definite answers (adsDisabled, consentNotGranted) drop.
      if (blocked == AdBlockReason.internalError) return;
      if (_state.value is! AdLoaded) return; // changed while awaiting
      _timer?.cancel();
      _dropHandle();
      noteBlocked(blocked);
      _state.value = AdBlocked(blocked);
      _scheduleGateRecheck();
    } else if (state is AdIdle || state is AdFailed || state is AdBlocked) {
      // The gate may have just (re)opened — load() re-checks it itself, so
      // this simply short-circuits the pending backoff.
      if (state is AdFailed) _state.value = const AdIdle();
      await load();
    }
    // AdLoading resolves on its own; AdShowing is on screen — the dismiss
    // path reloads through the gate anyway.
  }

  @override
  Future<AdShowResult> show() => showEngine();

  /// How long [show] waits for the SDK to put a dispatched ad ON SCREEN
  /// before it completes with `AdShowResult.failed` (kind `timeout`), so an
  /// ad the SDK never presents cannot hold the app's flow forever. Once the ad
  /// is on screen there is no bound: [show] completes when the user closes it,
  /// however long that takes (a user may leave the app mid-video and finish it
  /// later — the result must still carry the reward). The ad itself is never
  /// touched: the controller keeps following the SDK's events.
  static const presentationTimeout = Duration(seconds: 30);

  /// The show in progress — dispatched, waiting for the ad to close.
  _ShowAttempt? _attempt;

  /// Completes the show in progress, once, with [build]'s result.
  void _finishShow(AdShowResult Function(_ShowAttempt attempt) build) {
    final attempt = _attempt;
    if (attempt == null) return;
    _attempt = null;
    attempt.timer?.cancel();
    if (!attempt.completer.isCompleted) {
      attempt.completer.complete(build(attempt));
    }
  }

  /// Records [reason] and reports it as the result of a refused show.
  AdShowResult _refused(AdBlockReason reason) {
    noteBlocked(reason);
    return AdShowResult.blocked(reason);
  }

  /// The full show engine, shared by every format. [onReward] is forwarded
  /// to the handle for the rewarded formats (their public `show(onReward:)`
  /// overrides call this); the base [show] never passes one.
  ///
  /// [confirm], when supplied, runs AFTER every policy check has passed and
  /// WHILE the coordinator claim is held, immediately before the ad is
  /// dispatched — the rewarded interstitial presents its mandatory intro
  /// there (4.0 audit). Ordering is the point, twice over: (a) every
  /// consent/cap/pacing refusal happens BEFORE the user is promised an ad,
  /// so accepting the intro can no longer end in "no ad, no reward"; (b) the
  /// claim spans the intro, so a warm-return app-open cannot stack over it.
  /// Returning false (the user skipped; report the reason yourself before
  /// returning) or throwing rolls everything back to a warm [AdLoaded].
  ///
  /// Completes when the dispatched ad CLOSES, or at once when the show is
  /// refused or fails (6.0); an ad the SDK never presents completes after
  /// [presentationTimeout].
  @protected
  Future<AdShowResult> showEngine({
    OnUserEarnedReward? onReward,
    Future<bool> Function()? confirm,
  }) async {
    if (_disposed) return const AdShowResult.blocked(AdBlockReason.notReady);
    if (_state.value is AdShowing) {
      return const AdShowResult.blocked(AdBlockReason.otherAdShowing);
    }
    final handle = _handle;
    if (handle == null || !isReady) {
      unawaited(load()); // warm one up for the next natural break
      return _refused(AdBlockReason.notReady);
    }
    if (isExpired) {
      // Stale inventory (the proactive timer did not fire — e.g. the app was
      // suspended past the ad's maximum age): discard, keep a fresh one warm,
      // show nothing. Showing it risks a failed display, or one that does
      // not count.
      noteBlocked(AdBlockReason.expired);
      discardCurrentAd();
      return const AdShowResult.blocked(AdBlockReason.expired);
    }

    // Atomically check-and-claim the coordinator BEFORE any await — see
    // FullScreenAdCoordinator.tryEnter doc. An await-separated check (via
    // AdGate.canShow, which reads the coordinator too) lets two
    // independently-gated controllers — e.g. interstitial + app open —
    // both observe "nothing is showing" in the same turn and both
    // proceed, so this bypasses gate.canShow's coordinator check and does
    // its own atomic one instead. gate.canLoad + caps.canShow cover the
    // remaining (consent/enabled/frequency-cap) checks.
    if (!_coordinator.tryEnter()) {
      return _refused(AdBlockReason.otherAdShowing);
    }
    _enteredCoordinator = true;
    // Set Showing synchronously, in the same turn as the coordinator
    // claim above, so a concurrent show() call on THIS controller also
    // sees it immediately and bails.
    _state.value = const AdShowing();

    // Inside the try below every rollback is AWAITED: a bare
    // `return rejectAndRollBack();` hands back its Future, so a throw from the
    // rollback itself would skip the catch and leave the slot at AdShowing
    // with the claim flag set (5.3.1; Dart 3.13 flags it as
    // unawaited_return_in_try_block). The catch then runs the rollback again,
    // which is safe: the state write is a no-op the second time, and exit()
    // runs again only if the first call threw (the flag is cleared after it).
    Future<AdShowResult> rejectAndRollBack(AdBlockReason reason) async {
      _exitCoordinator();
      if (_disposed) return AdShowResult.blocked(reason);
      if (isExpired) {
        // The ad aged out while this show held the slot (a long rewarded
        // intro): drop and reload in the same turn as the claim release —
        // never back to AdLoaded first (ADR-075).
        discardCurrentAd();
      } else {
        _state.value = const AdLoaded();
        // The expiry timer may have fired (and done nothing) during AdShowing.
        _scheduleExpiry();
      }
      return AdShowResult.blocked(reason);
    }

    // A warm ad that must not be shown at all (stale consent, or expired) is
    // dropped and reloaded in the same turn as the claim release — never
    // rolled back to AdLoaded first (5.3.1). That rollback notified `state`
    // listeners a microtask before the discard: a listener's show() claimed
    // the doomed handle in between, the discard then dropped it from under
    // that show and started a load, and that show's own discard started a
    // second one, leaking a handle (ADR-075).
    AdShowResult releaseAndDiscard(AdBlockReason reason) {
      _exitCoordinator();
      discardCurrentAd();
      return AdShowResult.blocked(reason);
    }

    // The graph was disposed while this show awaited a check: dispose()
    // already rolled everything back.
    const disposedMidShow = AdShowResult.blocked(AdBlockReason.notReady);

    // These preconditions run AFTER the coordinator has been claimed and
    // AdShowing written (both must be synchronous — ADR-024), so any throw in
    // here MUST roll both back. A corrupt shared_preferences backend makes
    // `_caps.canShow` throw a PlatformException, and the plugin's
    // `canRequestAds()` can throw too; before this guard such a throw escaped
    // show() with the coordinator still claimed, permanently blocking EVERY
    // full-screen format (interstitial, rewarded, rewarded-interstitial and
    // app-open) for the rest of the session. Review finding #1 fixed only the
    // symmetric hole around `handle.show()`; this is the other half.
    try {
      // The CHEAP show checks, not loadBlockReason: a warm handle proves the
      // config gate and consent settle already passed at load time, and this
      // runs while holding the coordinator claim — awaiting a network-bound
      // consent re-attempt here would freeze every full-screen format behind
      // it (2026-07 audit). canRequestAds() is still read live, so a consent
      // withdrawal between load and show is still respected.
      final blocked = await _gate.showBlockReason(slot);
      if (blocked != null) {
        noteBlocked(blocked);
        return await rejectAndRollBack(blocked);
      }
      if (_disposed) return disposedMidShow;
      if (!await _caps.canShow(slot)) {
        noteBlocked(AdBlockReason.frequencyCapped);
        return await rejectAndRollBack(AdBlockReason.frequencyCapped);
      }
      if (_disposed) return disposedMidShow;
      if (!canShowExtra()) {
        noteBlocked(AdBlockReason.userActionPacing);
        return await rejectAndRollBack(AdBlockReason.userActionPacing);
      }
      // The confirm hook (the rewarded-interstitial intro) runs LAST, with
      // every policy check already passed and the claim held. It is
      // user-facing and unbounded — the state is AdShowing throughout, so
      // the expiry timer cannot discard the handle mid-intro and re-entrant
      // show() calls bail on the AdShowing guard.
      if (confirm != null && !await confirm()) {
        return await rejectAndRollBack(AdBlockReason.introSkipped);
      }
      // The confirm hook can outlive the graph (the user backgrounds the
      // app on the intro and the screen is popped): dispose() already
      // released the claim and dropped the handle — do not show.
      if (_disposed) return disposedMidShow;
      // RE-VALIDATE after the unbounded confirm hook (4.1 audit). The checks
      // above ran BEFORE the intro, which the user may sit on for minutes:
      // Remove-Ads can be bought and the warm ad can age past maxAdAge in
      // that window. Re-run the cheap live checks (no network/config join —
      // showBlockReason is the same subset the show path already trusts) and
      // re-check expiry; a stale or no-longer-permitted ad is rolled back
      // rather than shown. internalError is a transient hiccup — proceed
      // (mirrors recheckGate), never waste an accepted intro on a blip.
      if (confirm != null) {
        final after = await _gate.showBlockReason(slot);
        if (_disposed) return disposedMidShow;
        if (after != null && after != AdBlockReason.internalError) {
          noteBlocked(after);
          return await rejectAndRollBack(after);
        }
        if (isExpired) {
          noteBlocked(AdBlockReason.expired);
          return releaseAndDiscard(AdBlockReason.expired);
        }
      }
    } catch (_) {
      // Degrade to "don't show", never to "wedged forever".
      return rejectAndRollBack(AdBlockReason.internalError);
    }
    // FINAL synchronous dispatch boundary (5.2.1). Every check above ran BEFORE
    // one or more awaits (showBlockReason, caps.canShow, and — for the rewarded
    // interstitial — the unbounded intro). A disableAds() or consent mutation
    // that landed during those awaits is deliberately ignored by _recheckAll
    // while AdShowing, and the warm ad can age past maxAdAge during a slow
    // cap-store hydration — so the previously-captured handle could otherwise be
    // dispatched despite being revoked or stale. Re-verify only the cheap
    // SYNCHRONOUS facts that can have gone stale (no network/consent flow, no
    // async cap recompute), in the same turn as handle.show() below.
    if (_disposed) return disposedMidShow;
    if (!_gate.isEnabled) {
      // Ads disabled mid-show: do not dispatch, and do not leave it warm under
      // adsDisabled (mirrors recheckGate, which could not touch AdShowing).
      noteBlocked(AdBlockReason.adsDisabled);
      _exitCoordinator();
      _timer?.cancel();
      _dropHandle();
      if (!_disposed) _state.value = const AdBlocked(AdBlockReason.adsDisabled);
      _scheduleGateRecheck();
      return const AdShowResult.blocked(AdBlockReason.adsDisabled);
    }
    if (_loadedGeneration != _gate.consentGeneration) {
      // Consent mutated mid-show: the warm ad carries stale consent.
      // Release the claim, then drop + reload through the fresh gate.
      return releaseAndDiscard(AdBlockReason.notReady);
    }
    if (isExpired) {
      // Aged past maxAdAge mid-show (e.g. a slow cap hydration crossed expiry):
      // discard rather than show a stale ad that may fail or not count.
      noteBlocked(AdBlockReason.expired);
      return releaseAndDiscard(AdBlockReason.expired);
    }

    // Dispatching. The attempt is in place BEFORE handle.show() so content
    // events that arrive while the dispatch is still awaited are not lost.
    final attempt = _ShowAttempt();
    _attempt = attempt;
    attempt.timer = Timer(presentationTimeout, () {
      if (!identical(_attempt, attempt) || attempt.showedOnScreen) return;
      _finishShow(
        (_) => const AdShowResult.failed(
          AdFlowError(
            AdFlowErrorKind.timeout,
            'The ad was dispatched, but the SDK did not put it on screen.',
          ),
        ),
      );
    });
    // A reward is granted at most once per ad, even if the SDK misfires —
    // and the app's grant callback is isolated, so an app bug inside it
    // cannot corrupt the show flow or become an unhandled platform-callback
    // error (4.0 audit). The reward is also kept for the show's result.
    var granted = false;
    void onRewardOnce(RewardEarned reward) {
      if (granted) return;
      granted = true;
      attempt.reward = reward;
      if (onReward != null) {
        guardedCallback(() => onReward(reward), debugName: 'onReward');
      }
    }

    // Not awaited before returning: the result is bounded by
    // [presentationTimeout] and [dispose] even if the platform call never
    // replies.
    unawaited(_dispatch(handle, attempt, onRewardOnce));
    return attempt.completer.future;
  }

  /// Hands the ad to the SDK and handles a dispatch that throws.
  Future<void> _dispatch(
    FullScreenAdHandle handle,
    _ShowAttempt attempt,
    OnUserEarnedReward onReward,
  ) async {
    try {
      await handle.show(onUserEarnedReward: onReward);
    } catch (e) {
      // The documented AdSdk.show contract says failures arrive via
      // AdFailedToShowEvent, never a rejected Future — but a real
      // implementation can still violate that (ad released between load
      // and show, channel error, mediation failure). Without this guard
      // the coordinator claim and AdShowing state above are never rolled
      // back, wedging every full-screen format for the rest of the
      // session (review finding #1). Only while this ad is still the
      // current one: a late throw must not tear down a newer ad.
      final error = AdFlowError(AdFlowErrorKind.showFailed, '$e');
      if (identical(_handle, handle)) {
        _exitCoordinator();
        _dropHandle();
        if (!_disposed) {
          _state.value = AdFailed(error);
          unawaited(load());
        }
      }
      if (identical(_attempt, attempt)) {
        _finishShow((_) => AdShowResult.failed(error));
      }
      return;
    }
    _lastBlockReason = null;
    onShown();
  }

  void _onContentEvent(FullScreenAdEvent event) {
    if (_disposed) return;
    switch (event) {
      case AdShowedEvent():
        // The SDK confirms the ad is really on screen. The impression is NOT
        // recorded here — it is recorded on dismiss (see below, ADR-040).
        // Coordinator entry already happened synchronously in show().
        _impressionPending = true;
        final attempt = _attempt;
        if (attempt != null) {
          // On screen: from here show() waits for the close, unbounded.
          attempt.showedOnScreen = true;
          attempt.timer?.cancel();
        }
      case AdDismissedEvent():
        // Record the impression HERE, not on AdShowedEvent (ADR-040).
        //
        // Every cap timestamp — including the global cross-format minGap — is
        // stamped from this moment, so the gap between two full-screen ads is
        // measured from when the previous one CLOSED. Stamping it at show time
        // meant the gap ran down while the user was still watching: a 30s
        // rewarded ad under a 15s global gap "used up" the whole gap on
        // screen, so an interstitial could fire the instant the user closed it
        // — two full-screen ads back to back, which is the exact thing the
        // global cap exists to prevent.
        _recordImpressionIfPending();
        // Single-use spent: dispose and immediately preload the next
        // (invariant 7, ADR-011).
        _exitCoordinator();
        _dropHandle();
        _state.value = const AdIdle();
        _finishShow((a) => AdShowResult.shown(reward: a.reward));
        unawaited(load());
      case AdFailedToShowEvent(:final error):
        // If the ad had already reached the screen, it still counts.
        _recordImpressionIfPending();
        _exitCoordinator();
        _dropHandle();
        _state.value = AdFailed(error);
        _finishShow(
          (a) => a.showedOnScreen
              ? AdShowResult.shown(reward: a.reward)
              : AdShowResult.failed(error),
        );
        unawaited(load()); // AdFailed passes the load guard → AdLoading
      case AdClickedEvent():
        // Reported, and nothing else: a click changes no state here. The
        // subscription belongs to the current handle, so it is the ad clicked.
        _dispatchClicked();
      case AdImpressionEvent():
        break;
    }
  }

  /// Forwards a paid event to the app with its slot tag, isolated (an
  /// analytics-hook bug must never surface as an unhandled stream error).
  void _dispatchPaid(AdPaidEvent event) {
    final onPaid = _onPaid;
    if (onPaid == null) return;
    guardedCallback(
      () => onPaid(event.taggedWithSlot(slot)),
      debugName: 'onPaidEvent',
    );
  }

  /// Reports a click on this slot's ad to the app, isolated like
  /// [_dispatchPaid]: the app needs the click for a guard against invalid
  /// clicks, and only ad_flow receives it (ADR-088).
  void _dispatchClicked() {
    final onClicked = _onClicked;
    if (onClicked == null) return;
    final handle = _handle;
    final event = clickEventFor(
      slot: slot,
      adUnitId: adUnitId,
      isFullScreen: true,
      response: () => handle?.response,
    );
    guardedCallback(() => onClicked(event), debugName: 'onAdClicked');
  }

  /// Records the impression for an ad that reached the screen, exactly once.
  ///
  /// A throwing store must not become an unhandled async error — losing one
  /// recorded impression (slightly loose capping) beats crashing the zone.
  void _recordImpressionIfPending() {
    if (!_impressionPending) return;
    _impressionPending = false;
    unawaited(_caps.recordImpression(slot).catchError((Object _) {}));
  }

  void _exitCoordinator() {
    if (_enteredCoordinator) {
      _coordinator.exit();
      _enteredCoordinator = false;
    }
  }

  void _scheduleRetry() {
    _attempts++;
    _timer?.cancel();
    if (_retry.shouldRetry(_attempts)) {
      _timer = Timer(_retry.nextDelay(_attempts), () {
        // Only act while still in the failed state this timer was armed
        // for — a manual show()-triggered load() (or another retry timer,
        // impossible by construction since _timer is single-slot, but a
        // gate-recheck could not race here either) may have already
        // recovered the controller to AdLoaded/AdShowing by the time this
        // fires. Stomping that back to AdIdle would leak the current
        // handle/subscription and force an unrelated second load (review
        // finding #3).
        if (_disposed || _state.value is! AdFailed) return;
        _state.value = const AdIdle();
        unawaited(load());
      });
    } else {
      _timer = Timer(_retry.cooldown, () {
        if (_disposed || _state.value is! AdFailed) return;
        _attempts = 0;
        _state.value = const AdIdle();
        unawaited(load());
      });
    }
  }

  /// Re-checks the gate after a backoff when a load was blocked (consent not
  /// settled / ads disabled) rather than failed — otherwise a slot whose one
  /// preload attempt happened to land while the gate was shut stays idle
  /// forever with nothing left to prompt a retry.
  ///
  /// Uses [RetryPolicy.gateRecheckDelay] (exponential from baseDelay, capped
  /// at maxDelay) rather than the 5-minute failure cooldown: a closed gate is
  /// a "not yet", not an error, and the common case — consent resolving a
  /// second or two after the first frame — must not cost a five-minute wait.
  void _scheduleGateRecheck() {
    _gateAttempts++;
    _timer?.cancel();
    _timer = Timer(_retry.gateRecheckDelay(_gateAttempts), () {
      if (_disposed) return;
      unawaited(load());
    });
  }

  void _dropHandle() {
    safeUnawaited(_contentSub?.cancel(), debugName: 'subscription');
    safeUnawaited(_paidSub?.cancel(), debugName: 'subscription');
    _contentSub = null;
    _paidSub = null;
    final handle = _handle;
    _handle = null;
    if (handle != null) safeUnawaited(handle.dispose(), debugName: 'handle');
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    // An ad that reached the screen but is torn down before its dismiss event
    // arrives still happened — record it, or the cap under-counts and the next
    // ad could fire too soon.
    _recordImpressionIfPending();
    _timer?.cancel();
    _timer = null;
    _exitCoordinator();
    _dropHandle();
    _finishShow(
      (a) => a.showedOnScreen
          ? AdShowResult.shown(reward: a.reward)
          : const AdShowResult.blocked(AdBlockReason.notReady),
    );
    _state.dispose();
  }
}

/// One dispatched show, waiting for its ad to close.
class _ShowAttempt {
  final completer = Completer<AdShowResult>();

  /// The SDK reported the ad on screen.
  bool showedOnScreen = false;

  /// The reward the user earned during this show, if any.
  RewardEarned? reward;

  /// The [FullScreenAdControllerBase.presentationTimeout] bound.
  Timer? timer;
}
