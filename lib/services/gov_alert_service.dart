import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../models/gov_alert_models.dart';

class GovAlertService {
  static const String _seenKey = 'kong_seen_gov_alerts';
  final FlutterLocalNotificationsPlugin _noti = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initNotifications() async {
    if (kIsWeb || _initialized) return;
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _noti.initialize(const InitializationSettings(android: androidInit));
    final androidPlugin =
        _noti.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    _initialized = true;
  }

  Future<void> showSystemAlert(GovAlertItem item) async {
    if (kIsWeb) return;
    await initNotifications();
    const details = AndroidNotificationDetails(
      'kong_gov_alerts',
      '재난문자 및 기관 실시간 상황',
      channelDescription: '행정안전부 재난문자, 국토교통부 도로·교통 돌발 알림',
      importance: Importance.high,
      priority: Priority.high,
    );
    await _noti.show(
      item.id.hashCode & 0x7fffffff,
      '[${item.source}] ${item.severity} · ${item.region}',
      item.message,
      const NotificationDetails(android: details),
    );
  }

  Future<List<GovAlertItem>> fetchLatestAlerts({
    String regionFilter = '은평',
    bool notifyNew = true,
  }) async {
    final items = <GovAlertItem>[];

    if (ApiConfig.dataGoKrKey.isNotEmpty) {
      try {
        final uri = Uri.parse(
          'https://apis.data.go.kr/1613000/IncidentInfoInqireService/getIncidentInfoList'
          '?serviceKey=${Uri.encodeComponent(ApiConfig.dataGoKrKey)}&_type=json&numOfRows=20',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(utf8.decode(res.bodyBytes));
          final raw = decoded['response']?['body']?['items']?['item'];
          final list = raw is List ? raw : (raw is Map ? [raw] : const []);
          for (var i = 0; i < list.length; i++) {
            final m = list[i] as Map<String, dynamic>;
            final msg = (m['incidentMsg'] ?? m['roadDrcTrcfNm'] ?? '').toString().trim();
            if (msg.isEmpty) continue;
            final region = (m['regionNm'] ?? '전국').toString();
            items.add(GovAlertItem(
              id: 'molit_${m['incidentId'] ?? i}_$msg',
              source: '국토교통부',
              region: region,
              severity: '주의',
              message: msg,
              issuedAt: DateTime.now(),
            ));
          }
        }
      } catch (_) {}
    }

    if (items.isEmpty) {
      items.add(GovAlertItem(
        id: 'fallback_${DateTime.now().hour}',
        source: '기관 피드 대기',
        region: regionFilter.isEmpty ? '전국' : regionFilter,
        severity: '안내',
        message: '재난문자·국토부 돌발 응답 대기 중입니다. 승인 API 연결 시 자동 표시됩니다.',
        issuedAt: DateTime.now(),
      ));
    }

    final q = regionFilter.trim();
    final filtered = q.isEmpty
        ? items
        : items
            .where((e) =>
                e.region.contains(q) ||
                e.message.contains(q) ||
                e.source.contains('대기'))
            .toList();
    final listToUse = filtered.isNotEmpty ? filtered : items;

    if (notifyNew && !kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final seen = (prefs.getStringList(_seenKey) ?? <String>[]).toSet();
      var changed = false;
      for (final item in listToUse) {
        if (item.source == '기관 피드 대기') continue;
        if (!seen.contains(item.id)) {
          seen.add(item.id);
          changed = true;
          await showSystemAlert(item);
        }
      }
      if (changed) {
        await prefs.setStringList(_seenKey, seen.toList().take(200).toList());
      }
    }

    return listToUse;
  }
}
