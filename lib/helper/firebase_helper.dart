import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';

class FirebaseHelper {
  void subscribeFirebaseTopic() async {
    try {
      if (Platform.isIOS) {
        String? apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        if (apnsToken == null) {
          await Future<void>.delayed(const Duration(seconds: 3));
          apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        }
        if (apnsToken != null) {
          await FirebaseMessaging.instance.subscribeToTopic('driver_maintenance_mode_on');
          await FirebaseMessaging.instance.subscribeToTopic('driver_maintenance_mode_off');
          await FirebaseMessaging.instance.subscribeToTopic('drivers_send_notification');
        }
      } else {
        await FirebaseMessaging.instance.subscribeToTopic('driver_maintenance_mode_on');
        await FirebaseMessaging.instance.subscribeToTopic('driver_maintenance_mode_off');
        await FirebaseMessaging.instance.subscribeToTopic('drivers_send_notification');
      }
    } catch (_) {
      // Never throw unhandled async errors if APNs/Firebase is unavailable.
    }
  }
}
