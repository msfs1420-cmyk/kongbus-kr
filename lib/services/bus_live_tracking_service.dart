import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../config/api_config.dart';
import '../models/bus_models.dart';

class BusLiveTrackingService {
  Future<List<LatLng>> fetchRoutePath(String cityCode, String routeId) async {
    if (ApiConfig.dataGoKrKey.isEmpty || routeId.isEmpty) return const [];
    try {
      final uri = Uri.parse(
        '${ApiConfig.tagoRouteBase}/getRouteAcctoThrghSttnList'
        '?serviceKey=${Uri.encodeComponent(ApiConfig.dataGoKrKey)}'
        '&pageNo=1&numOfRows=120&_type=json'
        '&cityCode=$cityCode&routeId=${Uri.encodeComponent(routeId)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final raw = decoded['response']?['body']?['items']?['item'];
      final list = raw is List ? raw : (raw is Map ? [raw] : <dynamic>[]);
      return list
          .map((e) {
            final m = e as Map<String, dynamic>;
            final lat = double.tryParse((m['gpslati'] ?? '').toString());
            final lng = double.tryParse((m['gpslong'] ?? '').toString());
            if (lat == null || lng == null || lat == 0 || lng == 0) return null;
            return LatLng(lat, lng);
          })
          .whereType<LatLng>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<BusVehicle>> fetchVehicles(String cityCode, String routeId) async {
    if (ApiConfig.dataGoKrKey.isEmpty || routeId.isEmpty) return const [];
    try {
      final uri = Uri.parse(
        '${ApiConfig.tagoLocBase}/getRouteAcctoBusLcList'
        '?serviceKey=${Uri.encodeComponent(ApiConfig.dataGoKrKey)}'
        '&pageNo=1&numOfRows=60&_type=json'
        '&cityCode=$cityCode&routeId=${Uri.encodeComponent(routeId)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final raw = decoded['response']?['body']?['items']?['item'];
      final list = raw is List ? raw : (raw is Map ? [raw] : <dynamic>[]);
      return list
          .map((e) {
            final m = e as Map<String, dynamic>;
            final lat = double.tryParse((m['gpslati'] ?? '').toString());
            final lng = double.tryParse((m['gpslong'] ?? '').toString());
            if (lat == null || lng == null || lat == 0 || lng == 0) return null;
            return BusVehicle(
              vehicleNo: (m['vehicleno'] ?? m['vehiclenm'] ?? '차량').toString(),
              nodeId: (m['nodeid'] ?? '').toString(),
              nodeName: (m['nodenm'] ?? '').toString(),
              nodeOrder: int.tryParse((m['nodeord'] ?? '0').toString()) ?? 0,
              lat: lat,
              lng: lng,
            );
          })
          .whereType<BusVehicle>()
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
