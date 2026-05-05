import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  NotificationService._internal();

  factory NotificationService() {
    return _instance;
  }

  Future<void> initialize() async {
    // Initialize timezone data
    tzdata.initializeTimeZones();
    
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iOSSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iOSSettings,
    );

    await _notificationsPlugin.initialize(initSettings);
  }

  Future<bool> requestPermissions() async {
    final notificationStatus = await Permission.notification.request();
    print('Notification permission status: $notificationStatus');
    
    // Try to request exact alarm permission (Android 12+)
    try {
      final exactAlarmStatus = await Permission.scheduleExactAlarm.request();
      print('Exact alarm permission status: $exactAlarmStatus');
    } catch (e) {
      print('Could not request exact alarm permission (may not be available on this device): $e');
    }
    
    return notificationStatus.isGranted;
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
  }) async {
    try {
      print('Starting notification scheduling...');
      print('Notification ID: $id');
      print('Title: $title');
      print('Body: $body');
      print('Scheduled Time: $scheduledTime');
      
      // Ensure we have permission first
      final hasPermission = await requestPermissions();
      if (!hasPermission) {
        print('Notification permission not granted');
        return;
      }

      print('Permission granted, proceeding with scheduling...');

      // Convert to scheduled timezone
      final tz.TZDateTime scheduledDate =
          tz.TZDateTime.from(scheduledTime, tz.local);
      final now = tz.TZDateTime.now(tz.local);
      
      print('Current timezone: ${tz.local.name}');
      print('Scheduled Date (timezone aware): $scheduledDate');
      print('Current Date (timezone aware): $now');
      print('Time difference: ${scheduledDate.difference(now).inSeconds} seconds');

      // Only schedule if the time is in the future
      if (scheduledDate.isBefore(now)) {
        print('ERROR: Scheduled time is in the past');
        return;
      }

      final AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        'todo_notifications',
        'Todo Notifications',
        channelDescription: 'Notifications for todo reminders',
        importance: Importance.max,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
      );

      const DarwinNotificationDetails iOSDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      final NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: iOSDetails,
      );

      print('Attempting to schedule with alarmClock mode...');
      try {
        await _notificationsPlugin.zonedSchedule(
          id,
          title,
          body,
          scheduledDate,
          platformDetails,
          androidScheduleMode: AndroidScheduleMode.alarmClock,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        print('✓ Notification scheduled successfully (alarmClock mode) for $scheduledDate');
      } catch (e) {
        print('⚠ alarmClock mode failed: $e');
        print('Falling back to inexact mode...');
        
        await _notificationsPlugin.zonedSchedule(
          id,
          title,
          body,
          scheduledDate,
          platformDetails,
          androidScheduleMode: AndroidScheduleMode.inexact,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        print('✓ Notification scheduled successfully (inexact mode) for $scheduledDate');
      }
    } catch (e) {
      print('✗ Error scheduling notification: $e');
      print('Stack trace: $e');
    }
  }

  // Debug method to test notifications immediately
  Future<void> testNotification() async {
    try {
      print('Testing notification...');
      final permGranted = await requestPermissions();
      if (!permGranted) {
        print('Permission not granted for test');
        return;
      }

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        'todo_notifications',
        'Todo Notifications',
        channelDescription: 'Notifications for todo reminders',
        importance: Importance.max,
        priority: Priority.high,
      );

      const DarwinNotificationDetails iOSDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: iOSDetails,
      );

      await _notificationsPlugin.show(
        999,
        'Test Notification',
        'This is a test notification',
        platformDetails,
      );
      print('✓ Test notification sent');
    } catch (e) {
      print('✗ Error sending test notification: $e');
    }
  }

  Future<void> cancelNotification(int id) async {
    try {
      await _notificationsPlugin.cancel(id);
      print('Notification $id cancelled');
    } catch (e) {
      print('Error cancelling notification: $e');
    }
  }

  // Generate a unique ID based on todo ID
  static int generateNotificationId(String todoId) {
    return todoId.hashCode.abs() % 2147483647;
  }
}
