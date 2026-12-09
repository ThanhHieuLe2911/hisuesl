import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();

    try {
      final String timeZoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    }

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
      requestSoundPermission: true,
      requestBadgePermission: true,
      requestAlertPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(initializationSettings);

    if (Platform.isAndroid) {
      final androidImplementation = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidImplementation != null) {
        await androidImplementation.requestNotificationsPermission();
      }
    }
  }

  /// Đặt lịch nhắc học hằng ngày dạng reminder tiêu chuẩn (không chiếm toàn màn hình kiểu báo thức).
  Future<void> scheduleDailyNotification(int hour, int minute) async {
    await flutterLocalNotificationsPlugin.cancel(0);

    final scheduledTime = _nextInstanceOfTime(hour, minute);
    if (kDebugMode) {
      debugPrint('[Notification] Daily reminder scheduled: $scheduledTime');
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'daily_reminder_channel_v5',
        'Nhắc nhở học tập',
        channelDescription: 'Thông báo nhắc nhở học tiếng Anh hằng ngày',
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
        icon: '@mipmap/ic_launcher',
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        0,
        'Đến giờ học tiếng Anh rồi!',
        'Vào ôn vài phút cùng HisuESL để giữ vững chuỗi Streak nhé!',
        scheduledTime,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Fallback an toàn trên Android 14+ nếu người dùng không cấp quyền Exact Alarm
      await flutterLocalNotificationsPlugin.zonedSchedule(
        0,
        'Đến giờ học tiếng Anh rồi!',
        'Vào ôn vài phút cùng HisuESL để giữ vững chuỗi Streak nhé!',
        scheduledTime,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);

    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  Future<void> showInstantNotification() async {
    await flutterLocalNotificationsPlugin.show(
      1,
      'Kiểm tra thông báo',
      'Thông báo nhắc học HisuESL đang hoạt động tốt!',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'test_channel',
          'Test Channel',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  /// Đặt lịch thông báo nhắc ôn tập SRS (ID = 2, tách riêng với nhắc học hằng ngày ID = 0).
  Future<void> scheduleSrsReviewNotification({
    required DateTime scheduledAt,
    required int dueCount,
  }) async {
    await flutterLocalNotificationsPlugin.cancel(2);

    final tzTime = tz.TZDateTime.from(scheduledAt, tz.local);
    if (kDebugMode) {
      debugPrint('[Notification] SRS review scheduled ($dueCount due): $tzTime');
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'srs_review_channel_v1',
        'Nhắc ôn lại câu sai',
        channelDescription:
            'Nhắc bạn ôn lại các câu từng làm sai đúng thời điểm để nhớ lâu hơn',
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.public,
        icon: '@mipmap/ic_launcher',
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    final body = dueCount > 1
        ? 'Bạn có $dueCount câu hay sai đến hạn ôn hôm nay — vào ôn vài phút để nhớ lâu nhé!'
        : 'Đã đến hạn ôn tập lại câu từng làm sai — vào ôn nhanh cùng HisuESL nhé!';

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        2,
        'Đến giờ ôn lại câu sai rồi!',
        body,
        tzTime,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        2,
        'Đến giờ ôn lại câu sai rồi!',
        body,
        tzTime,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  Future<void> cancelSrsNotification() async {
    await flutterLocalNotificationsPlugin.cancel(2);
  }

  Future<void> cancelAll() async {
    await flutterLocalNotificationsPlugin.cancelAll();
  }
}