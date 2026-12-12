import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class MarketNotificationService {
  MarketNotificationService._();

  static final MarketNotificationService instance = MarketNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      windows: WindowsInitializationSettings(
        appName: 'MarketPilot AI',
        appUserModelId: 'OpenAI.MarketPilotAI.Desktop',
        guid: '7c5c4d81-8b3e-4f25-ae74-7e9d3d7b8124',
      ),
    );
    await _plugin.initialize(settings);
    _initialized = true;
  }

  Future<bool> requestPermission() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    return await android.requestNotificationsPermission() ?? false;
  }

  Future<void> showNews({
    required String articleId,
    required String title,
    required String body,
  }) async {
    await initialize();
    final safeTitle = title.length > 80 ? title.substring(0, 77) + '…' : title;
    final safeBody = body.length > 220 ? body.substring(0, 217) + '…' : body;
    final id = articleId.hashCode & 0x7fffffff;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'market_news',
        'Market news',
        channelDescription: 'New stock and cryptocurrency headlines',
        importance: Importance.high,
        priority: Priority.high,
      ),
      windows: WindowsNotificationDetails(),
    );
    await _plugin.show(
      id,
      'MarketPilot AI · ' + safeTitle,
      safeBody,
      details,
      payload: articleId,
    );
  }
}
