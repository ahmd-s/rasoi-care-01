// Shares technician GPS with the authenticated backend during the scheduled
// on-duty window, and for the duration of any active job — see
// technician_location_service.dart.
//
// This listens to [jobsFeedTickProvider] (bumped by the UI after every real
// fetch/action against [repositoryProvider] completes — see providers.dart)
// rather than being driven directly by screens, so on-duty toggles, job
// acceptance, and job-status advances all naturally trigger a re-check no
// matter which screen performed them. Nothing needs to call this directly;
// a screen just needs to `ref.watch` it once, while mounted, to keep it
// alive for as long as the technician is in the jobs flow (see
// tech_jobs_screen.dart, whose route is never disposed while job
// detail/close are pushed on top of it).
//
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../data/api/api_repository.dart';
import '../data/firebase/technician_location_service.dart';
import 'providers.dart';

/// Reports GPS while the approved technician is on duty between 10:00 and
/// 19:00 local time. An active job keeps customer tracking available outside
/// that window too. Value reflects whether reporting is currently running.
///
/// Best-effort only: a location-permission denial, a GPS fix failure, or a
/// backend write failure means an update is missed — it never blocks the
/// on-duty toggle or job-status advancement, and never crashes the app.
final technicianLocationReporterProvider =
    NotifierProvider<TechnicianLocationReporterVM, bool>(
      TechnicianLocationReporterVM.new,
    );

class TechnicianLocationReporterVM extends Notifier<bool> {
  final _service = TechnicianLocationService();
  StreamSubscription<Position>? _positionSubscription;

  /// Set once a permission request has been denied this session, so we
  /// don't re-prompt the technician on every subsequent on-duty/job tick.
  bool _permissionDenied = false;

  /// True while a permission/service check from [_start] is in flight, so a
  /// second resync landing before it resolves (e.g. two rapid bumps) can't
  /// start a duplicate location stream.
  bool _starting = false;
  Timer? _scheduleTimer;
  Timer? _healthTimer;

  @override
  bool build() {
    ref.listen<int>(jobsFeedTickProvider, (_, _) => _resync());
    // Re-evaluate at the 10:00/19:00 boundary even if the technician leaves
    // the app open without any booking or duty-status changes.
    _scheduleTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _resync(),
    );
    _healthTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _checkLocationHealth(),
    );
    Future<void>.microtask(_resync);
    ref.onDispose(() {
      _scheduleTimer?.cancel();
      _healthTimer?.cancel();
      unawaited(_positionSubscription?.cancel());
      unawaited(_service.clearLocation());
    });
    return false;
  }

  void _resync() {
    final shouldRun = _shouldRun();
    if (shouldRun == state) return;
    if (shouldRun) {
      unawaited(_start());
    } else {
      _stop();
    }
  }

  Future<void> _start() async {
    if (_permissionDenied || _starting || _positionSubscription != null) return;
    _starting = true;
    try {
      try {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          _permissionDenied = true;
          if (_isScheduledShift()) {
            await _service.reportLocationStatus(
              available: false,
              reason: 'permission_denied',
            );
          }
          return;
        }
        if (!await Geolocator.isLocationServiceEnabled()) {
          if (_isScheduledShift()) {
            await _service.reportLocationStatus(
              available: false,
              reason: 'gps_disabled',
            );
          }
          return;
        }
      } catch (_) {
        if (_isScheduledShift()) {
          await _service.reportLocationStatus(
            available: false,
            reason: 'location_stream_error',
          );
        }
        return; // best-effort — e.g. no location support on this device
      }

      // A resync (another job completing, going off-duty) may have landed
      // while the permission prompt was up — don't start reporting into a
      // state that's no longer current.
      if (!_shouldRun()) return;

      final LocationSettings settings =
          defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 10,
              intervalDuration: const Duration(seconds: 15),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'Rasoi Care location sharing',
                notificationText:
                    'Location sharing is on while you are on duty (10 AM–7 PM).',
                notificationChannelName: 'On-duty location sharing',
                enableWakeLock: false,
                setOngoing: true,
              ),
            )
          : const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 10,
            );
      try {
        _positionSubscription =
            Geolocator.getPositionStream(locationSettings: settings).listen(
              (position) async {
                final ok = await _service.pushLocation(
                  lat: position.latitude,
                  lng: position.longitude,
                );
                // The backend is the authority on eligibility (approved, on
                // duty, active job): if it refuses, stop sharing.
                if (!ok && _positionSubscription != null) _stop();
              },
              onError: (_) {
                _positionSubscription?.cancel();
                _positionSubscription = null;
                state = false;
                if (_isScheduledShift()) {
                  unawaited(
                    _service.reportLocationStatus(
                      available: false,
                      reason: 'location_stream_error',
                    ),
                  );
                }
              },
            );
      } catch (_) {
        state = false;
        return;
      }
      state = true;
    } finally {
      _starting = false;
    }
  }

  /// Public method to manually restart tracking (e.g., after app returns from
  /// background). This is a no-op if tracking is already running or conditions
  /// are not met. Call this from app lifecycle observers if needed.
  Future<void> restartIfEligible() async {
    _resync();
  }

  /// Stops sharing and clears the stored fix. Awaited before sign-out so the
  /// DELETE still carries a valid token.
  Future<void> stopAndClear() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    state = false;
    await _service.clearLocation();
  }

  bool _shouldRun() {
    final repo = ref.read(repositoryProvider);
    if (repo is! ApiRepository) return false;
    if (!repo.techStats().onDuty) return false;
    return _isScheduledShift() || repo.hasActiveJob();
  }

  bool _isScheduledShift() {
    // Use India time explicitly so a device timezone change cannot shift the
    // contractual 10:00–19:00 window.
    final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return now.hour >= 10 && now.hour < 19;
  }

  Future<void> _checkLocationHealth() async {
    final repo = ref.read(repositoryProvider);
    if (repo is! ApiRepository ||
        !repo.techStats().onDuty ||
        !_isScheduledShift()) {
      return;
    }
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        await _service.reportLocationStatus(
          available: false,
          reason: 'permission_denied',
        );
        return;
      }
      _permissionDenied = false;
      if (!await Geolocator.isLocationServiceEnabled()) {
        await _service.reportLocationStatus(
          available: false,
          reason: 'gps_disabled',
        );
        return;
      }
      await _service.reportLocationStatus(available: true);
      if (!state) _resync();
    } catch (_) {
      await _service.reportLocationStatus(
        available: false,
        reason: 'location_stream_error',
      );
    }
  }

  void _stop() {
    unawaited(_positionSubscription?.cancel());
    _positionSubscription = null;
    state = false;
    unawaited(_service.clearLocation());
  }
}
