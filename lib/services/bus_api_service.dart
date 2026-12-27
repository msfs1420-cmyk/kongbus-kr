import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/bus_models.dart';

class BusApiService {
  final Map<String, DateTime> _lastFetch = {};
  final Map<String, List<BusArrival>> _cache = {};

  static const List<BusStop> presetStops = [
    BusStop(nodeId: 'GGB218000123', cityCode: '11', name: '구산사거리', arsId: '12-114', lat: 37.6114, lng: 126.9173),
    BusStop(nodeId: 'GGB218000124', cityCode: '11', name: '연신내역', arsId: '12-009', lat: 37.6190, lng: 126.9210),
    BusStop(nodeId: 'GGB218000125', cityCode: '11', name: '선일여고입구', arsId: '12-145', lat: 37.6163, lng: 126.9142),
    BusStop(nodeId: 'GGB218000126', cityCode: '11', name: '역촌역', arsId: '12-120', lat: 37.6060, lng: 126.9227),
    BusStop(nodeId: 'GGB218000127', cityCode: '11', name: '불광역', arsId: '12-005', lat: 37.6105, lng: 126.9298),
  ];

  static BusType classifyBusType(String routeNo, String routeTp) {
    final tp = routeTp.trim();
    if (tp.contains('간선')) return BusType.trunk;
    if (tp.contains('지선')) return BusType.branch;
    if (tp.contains('광역') || tp.contains('직행') || tp.contains('급행')) return BusType.express;
    if (tp.contains('순환')) return BusType.circular;
    if (tp.contains('마을')) return BusType.town;
    final clean = routeNo.replaceAll(RegExp(r'[^0-9A-Za-z가-힣]'), '');
    if (clean.startsWith('은평') || clean.startsWith('서대문') || clean.startsWith('마포')) return BusType.town;
    if (clean.startsWith('9') || clean.startsWith('M') || clean.startsWith('G')) return BusType.express;
    if (clean.length == 4) return BusType.branch;
    if (clean.length == 3) return BusType.trunk;
    if (clean.length == 2) return BusType.circular;
    return BusType.general;
  }

  String _estimateCongestion(BusType type, DateTime now) {
    final h = now.hour;
    final isRush = (h >= 7 && h <= 9) || (h >= 17 && h <= 20);
    if (type == BusType.trunk || type == BusType.express) return isRush ? '혼잡(추정)' : '보통(추정)';
    return isRush ? '보통(추정)' : '여유(추정)';
  }

  Future<List<BusStop>> findNearbyStops() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return presetStops;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)),
      );
      if (ApiConfig.dataGoKrKey.isEmpty) return _sortPresetsByDistance(pos.latitude, pos.longitude);
      final uri = Uri.parse(
        '${ApiConfig.tagoStopBase}/getCrdntPrxmtSttnList?serviceKey=${Uri.encodeComponent(ApiConfig.dataGoKrKey)}'
        '&pageNo=1&numOfRows=15&_type=json&gpsLati=${pos.latitude}&gpsLong=${pos.longitude}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return _sortPresetsByDistance(pos.latitude, pos.longitude);
      final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final raw = decoded['response']?['body']?['items']?['item'];
      final list = raw is List ? raw : (raw is Map ? [raw] : <dynamic>[]);
      if (list.isEmpty) return _sortPresetsByDistance(pos.latitude, pos.longitude);
      return list.map((item) {
        final m = item as Map<String, dynamic>;
        final lat = double.tryParse((m['gpslati'] ?? '0').toString()) ?? 0;
        final lng = double.tryParse((m['gpslong'] ?? '0').toString()) ?? 0;
        return BusStop(
          nodeId: (m['nodeid'] ?? '').toString(),
          cityCode: (m['citycode'] ?? '11').toString(),
          name: (m['nodenm'] ?? '정류장').toString(),
          arsId: (m['nodeno'] ?? '').toString(),
          lat: lat,
          lng: lng,
          distanceMeters: Geolocator.distanceBetween(pos.latitude, pos.longitude, lat, lng),
        );
      }).toList();
    } catch (_) {
      return presetStops;
    }
  }

  List<BusStop> _sortPresetsByDistance(double lat, double lng) {
    final copy = presetStops.map((s) => BusStop(
      nodeId: s.nodeId, cityCode: s.cityCode, name: s.name, arsId: s.arsId,
      lat: s.lat, lng: s.lng, distanceMeters: Geolocator.distanceBetween(lat, lng, s.lat, s.lng),
    )).toList();
    copy.sort((a, b) => (a.distanceMeters ?? 0).compareTo(b.distanceMeters ?? 0));
    return copy;
  }

  Future<List<BusStop>> searchStops(String keyword) async {
    final q = keyword.trim();
    if (q.isEmpty) return presetStops;
    final local = presetStops.where((s) => s.name.contains(q) || s.arsId.contains(q)).toList();
    if (ApiConfig.dataGoKrKey.isEmpty) {
      return local.isNotEmpty ? local : [BusStop(nodeId: 'SEARCH_${q.hashCode}', cityCode: '11', name: q, arsId: '검색정류장')];
    }
    try {
      final uri = Uri.parse(
        '${ApiConfig.tagoStopBase}/getSttnNoList?serviceKey=${Uri.encodeComponent(ApiConfig.dataGoKrKey)}'
        '&pageNo=1&numOfRows=15&_type=json&cityCode=11&nodeNm=${Uri.encodeComponent(q)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final raw = decoded['response']?['body']?['items']?['item'];
        final list = raw is List ? raw : (raw is Map ? [raw] : <dynamic>[]);
        if (list.isNotEmpty) {
          return list.map((item) {
            final m = item as Map<String, dynamic>;
            return BusStop(
              nodeId: (m['nodeid'] ?? '').toString(),
              cityCode: (m['citycode'] ?? '11').toString(),
              name: (m['nodenm'] ?? q).toString(),
              arsId: (m['nodeno'] ?? '').toString(),
              lat: double.tryParse((m['gpslati'] ?? '0').toString()) ?? 0,
              lng: double.tryParse((m['gpslong'] ?? '0').toString()) ?? 0,
            );
          }).toList();
        }
      }
    } catch (_) {}
    return local.isNotEmpty ? local : [BusStop(nodeId: 'SEARCH_${q.hashCode}', cityCode: '11', name: q, arsId: '검색정류장')];
  }

  List<BusArrival> _fallbackArrivals(BusStop stop, DateTime now) {
    final list = <BusArrival>[
      BusArrival(routeNo: '8774', busType: BusType.branch, destination: '선일여고입구 · 구산사거리 방면', stopsRemaining: 2, secondsRemaining: 195, congestion: _estimateCongestion(BusType.branch, now), isLowFloor: true, rawStatus: '예정 배차', isFallback: true),
      BusArrival(routeNo: '702A', busType: BusType.trunk, destination: '서오릉 · 종로1가 방면', stopsRemaining: 1, secondsRemaining: 110, congestion: _estimateCongestion(BusType.trunk, now), isLowFloor: true, rawStatus: '예정 배차', isFallback: true),
      BusArrival(routeNo: '7720', busType: BusType.branch, destination: '구산동 · 신촌기차역 방면', stopsRemaining: 4, secondsRemaining: 390, congestion: _estimateCongestion(BusType.branch, now), rawStatus: '예정 배차', isFallback: true),
      BusArrival(routeNo: '9709', busType: BusType.express, destination: '맥금동 · 광화문 방면', stopsRemaining: 3, secondsRemaining: 310, congestion: _estimateCongestion(BusType.express, now), rawStatus: '예정 배차', isFallback: true),
      BusArrival(routeNo: '은평03', busType: BusType.town, destination: '${stop.name} 순환 방면', stopsRemaining: 1, secondsRemaining: 95, congestion: '여유(추정)', rawStatus: '예정 배차', isFallback: true),
    ];
    list.sort((a, b) => a.secondsRemaining.compareTo(b.secondsRemaining));
    return list;
  }

  Future<List<BusArrival>> fetchArrivals(BusStop stop, {bool force = false}) async {
    final now = DateTime.now();
    final key = '${stop.cityCode}:${stop.nodeId}:${stop.name}';
    if (!force && _lastFetch[key] != null && now.difference(_lastFetch[key]!).inSeconds < 30 && _cache[key] != null) {
      return _cache[key]!;
    }
    if (ApiConfig.dataGoKrKey.isEmpty || stop.nodeId.startsWith('SEARCH_')) {
      final fb = _fallbackArrivals(stop, now);
      _lastFetch[key] = now;
      _cache[key] = fb;
      return fb;
    }
    try {
      final uri = Uri.parse(
        '${ApiConfig.tagoArrivalBase}/getSttnAcctoArvlPrearngeInfoList?serviceKey=${Uri.encodeComponent(ApiConfig.dataGoKrKey)}'
        '&pageNo=1&numOfRows=30&_type=json&cityCode=${stop.cityCode}&nodeId=${Uri.encodeComponent(stop.nodeId)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final raw = decoded['response']?['body']?['items']?['item'];
        final list = raw is List ? raw : (raw is Map ? [raw] : <dynamic>[]);
        if (list.isNotEmpty) {
          final parsed = list.map((item) {
            final m = item as Map<String, dynamic>;
            final routeNo = (m['routeno'] ?? '').toString();
            final routeTp = (m['routetp'] ?? '').toString();
            final bType = classifyBusType(routeNo, routeTp);
            return BusArrival(
              routeNo: routeNo,
              routeId: (m['routeid'] ?? '').toString(),
              busType: bType,
              destination: routeTp.isNotEmpty ? routeTp : '운행 중',
              stopsRemaining: int.tryParse((m['arrprevstationcnt'] ?? '0').toString()) ?? 0,
              secondsRemaining: int.tryParse((m['arrtime'] ?? '0').toString()) ?? 0,
              congestion: _estimateCongestion(bType, now),
              isLowFloor: (m['vehicletp'] ?? '').toString().contains('저상'),
              rawStatus: '실시간 TAGO',
              isFallback: false,
            );
          }).toList();
          parsed.sort((a, b) => a.secondsRemaining.compareTo(b.secondsRemaining));
          _lastFetch[key] = now;
          _cache[key] = parsed;
          return parsed;
        }
      }
    } catch (_) {}
    final fb = _fallbackArrivals(stop, now);
    _lastFetch[key] = now;
    _cache[key] = fb;
    return fb;
  }
}
