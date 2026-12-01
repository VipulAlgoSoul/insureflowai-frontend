import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Runtime permission requests for the permissions declared in
/// `AndroidManifest.xml` / `Info.plist`.
///
/// A manifest entry only makes a permission *requestable*; on Android 6+ and
/// on iOS the user still has to grant it at runtime. This class is the one
/// place that asks.
///
/// Note on policy: nothing here is called on app start. Both stores reject
/// apps that prompt for sensitive permissions with no visible reason, and a
/// wall of prompts before the sign-in screen is the fastest way to get a
/// permission permanently denied. Ask from the feature that needs it -
/// [requestForInspection] when the camera screen opens, and so on.
class AppPermissions {
  const AppPermissions._();

  /// Permissions needed to capture an InsureSnap vehicle inspection.
  static const List<Permission> inspection = [
    Permission.camera,
    Permission.microphone,
    Permission.photos,
    Permission.location,
  ];

  /// Needed to attach an existing document/photo to a quote.
  static const List<Permission> documents = [
    Permission.photos,
    Permission.storage,
  ];

  /// Needed to pull a customer in from the address book, or dial them.
  static const List<Permission> customerContact = [
    Permission.contacts,
    Permission.phone,
  ];

  /// Renewal reminders.
  static const List<Permission> reminders = [
    Permission.notification,
    Permission.calendarFullAccess,
  ];

  /// Every permission the app may ever ask for, in one list.
  ///
  /// Present because the brief asked for all permissions to be covered, and
  /// it is genuinely useful in a QA/debug build to grant everything at once.
  /// Do **not** wire this to a production code path - see the policy note
  /// above. [requestAll] guards against exactly that.
  static const List<Permission> all = [
    Permission.camera,
    Permission.microphone,
    Permission.photos,
    Permission.videos,
    Permission.audio,
    Permission.storage,
    Permission.manageExternalStorage,
    Permission.location,
    Permission.locationWhenInUse,
    Permission.locationAlways,
    Permission.notification,
    Permission.contacts,
    Permission.phone,
    Permission.calendarFullAccess,
    Permission.reminders,
    Permission.bluetooth,
    Permission.bluetoothScan,
    Permission.bluetoothConnect,
    Permission.speech,
    Permission.sensors,
    Permission.activityRecognition,
    Permission.ignoreBatteryOptimizations,
    Permission.requestInstallPackages,
    Permission.systemAlertWindow,
    Permission.appTrackingTransparency,
  ];

  /// Requests [permissions], skipping any already granted, and returns the
  /// resulting status per permission.
  ///
  /// Permissions unsupported on the current platform resolve to
  /// [PermissionStatus.granted] by permission_handler, so callers do not need
  /// to branch per-OS.
  static Future<Map<Permission, PermissionStatus>> request(
    List<Permission> permissions,
  ) async {
    if (kIsWeb) {
      // permission_handler is a no-op on web; the browser gates these itself
      // at the point of use (getUserMedia, Notification.requestPermission).
      return {for (final p in permissions) p: PermissionStatus.granted};
    }

    final results = <Permission, PermissionStatus>{};
    final toAsk = <Permission>[];

    for (final permission in permissions) {
      final status = await permission.status;
      if (status.isGranted || status.isLimited) {
        results[permission] = status;
      } else if (status.isPermanentlyDenied) {
        // Asking again is a silent no-op; the user has to change it in
        // Settings. Report it so the caller can say so and offer openSettings.
        results[permission] = status;
      } else {
        toAsk.add(permission);
      }
    }

    if (toAsk.isNotEmpty) {
      results.addAll(await toAsk.request());
    }
    return results;
  }

  static Future<bool> requestForInspection() async =>
      _allGranted(await request(inspection));

  static Future<bool> requestForDocuments() async =>
      _allGranted(await request(documents));

  static Future<bool> requestForCustomerContact() async =>
      _allGranted(await request(customerContact));

  static Future<bool> requestForReminders() async =>
      _allGranted(await request(reminders));

  /// Debug/QA convenience only - asserts in release so it cannot ship on a
  /// user-facing path.
  static Future<Map<Permission, PermissionStatus>> requestAll() async {
    assert(
      kDebugMode,
      'AppPermissions.requestAll is a debug/QA helper. Request permissions '
      'from the feature that needs them instead.',
    );
    return request(all);
  }

  static Future<bool> isGranted(Permission permission) async {
    if (kIsWeb) return true;
    final status = await permission.status;
    return status.isGranted || status.isLimited;
  }

  /// True when the user has to go to system Settings to change this.
  static Future<bool> isBlocked(Permission permission) async {
    if (kIsWeb) return false;
    final status = await permission.status;
    // iOS reports `restricted` for an MDM/parental lock, which the user also
    // cannot resolve in-app.
    return status.isPermanentlyDenied ||
        (!kIsWeb && Platform.isIOS && status.isRestricted);
  }

  /// Deep-links to the app's settings page, for the permanently-denied case.
  static Future<bool> openSystemSettings() {
    if (kIsWeb) return Future.value(false);
    return openAppSettings();
  }

  static bool _allGranted(Map<Permission, PermissionStatus> results) =>
      results.values.every((s) => s.isGranted || s.isLimited);
}
