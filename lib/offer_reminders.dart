import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'catalog.dart';

final offersPage = store.resolve('/shop/');
const offersPayload = 'daily-offers';

const _reminders = [
  (
    id: 7013,
    hour: 13,
    title: 'عروض Freshkicks',
    body: 'خد لفة سريعة وشوف عروض Freshkicks النهارده.',
  ),
  (
    id: 7020,
    hour: 20,
    title: 'جولة مسائية في Freshkicks',
    body: 'لو بتدور على حاجة جديدة، افتح المتجر وشوف العروض المتاحة.',
  ),
];

tz.TZDateTime nextOfferTime(tz.TZDateTime now, int hour) {
  final next = tz.TZDateTime(now.location, now.year, now.month, now.day, hour);
  if (next.isAfter(now)) return next;
  return tz.TZDateTime(now.location, now.year, now.month, now.day + 1, hour);
}

class OfferReminders {
  final _notifications = FlutterLocalNotificationsPlugin();

  Future<bool> initialize(void Function() onOpen) async {
    tzdata.initializeTimeZones();
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_freshkicks'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == offersPayload) onOpen();
      },
    );
    final launch = await _notifications.getNotificationAppLaunchDetails();
    return launch?.didNotificationLaunchApp == true &&
        launch?.notificationResponse?.payload == offersPayload;
  }

  Future<bool> requestPermission() async {
    if (Platform.isAndroid) {
      final android = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? false;
    }
    final ios = _notifications
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  Future<void> schedule() async {
    final now = tz.TZDateTime.now(tz.getLocation('Africa/Cairo'));
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'daily_offers',
        'Daily offers',
        channelDescription: 'Freshkicks offer reminders',
      ),
      iOS: DarwinNotificationDetails(),
    );
    try {
      for (final reminder in _reminders) {
        await _notifications.zonedSchedule(
          id: reminder.id,
          scheduledDate: nextOfferTime(now, reminder.hour),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
          title: reminder.title,
          body: reminder.body,
          payload: offersPayload,
        );
      }
    } catch (_) {
      await cancel();
      rethrow;
    }
  }

  Future<void> cancel() async {
    await Future.wait(
      _reminders.map((reminder) => _notifications.cancel(id: reminder.id)),
    );
  }
}
