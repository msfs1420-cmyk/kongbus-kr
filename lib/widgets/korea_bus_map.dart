import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/bus_models.dart';
import '../services/bus_api_service.dart';

class KoreaBusMap extends StatelessWidget {
  final BusStop selectedStop;
  final List<BusStop> stops;
  final String activeRouteNo;
  final DateTime lastMapSync;
  final int secondsToNextSync;
  final VoidCallback onSyncNow;
  final ValueChanged<BusStop> onSelectStop;

  const KoreaBusMap({
    super.key,
    required this.selectedStop,
    required this.stops,
    required this.activeRouteNo,
    required this.lastMapSync,
    required this.secondsToNextSync,
    required this.onSyncNow,
    required this.onSelectStop,
  });

  @override
  Widget build(BuildContext context) {
    final center = (selectedStop.lat != 0 && selectedStop.lng != 0)
        ? LatLng(selectedStop.lat, selectedStop.lng)
        : const LatLng(37.6163, 126.9142);

    final points = stops
        .where((s) => s.lat != 0 && s.lng != 0)
        .map((s) => LatLng(s.lat, s.lng))
        .toList();
    final routeLine = points.isNotEmpty
        ? points
        : BusApiService.presetStops.map((s) => LatLng(s.lat, s.lng)).toList();

    final syncLabel =
        '${lastMapSync.hour.toString().padLeft(2, '0')}:${lastMapSync.minute.toString().padLeft(2, '0')}:${lastMapSync.second.toString().padLeft(2, '0')}';

    return Column(
      children: [
        Container(
          width: double.infinity,
          color: const Color(0xFFE0E7FF),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '대한민국 맵 5분 자동갱신 · 최근 $syncLabel · 다음 ${secondsToNextSync ~/ 60}:${(secondsToNextSync % 60).toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(onPressed: onSyncNow, child: const Text('즉시갱신')),
            ],
          ),
        ),
        Expanded(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: center,
              initialZoom: 15,
              minZoom: 6,
              maxZoom: 18,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.msfs1420.kongbus',
              ),
              PolylineLayer(
                polylines: [
                  Polyline(points: routeLine, strokeWidth: 4, color: const Color(0xFF15803D)),
                ],
              ),
              MarkerLayer(
                markers: [
                  ...BusApiService.presetStops.map((s) {
                    final active = s.name == selectedStop.name;
                    return Marker(
                      point: LatLng(s.lat, s.lng),
                      width: active ? 92 : 76,
                      height: 44,
                      child: GestureDetector(
                        onTap: () => onSelectStop(s),
                        child: Column(
                          children: [
                            Icon(
                              Icons.directions_bus,
                              color: active ? const Color(0xFFDC2626) : const Color(0xFF1D4ED8),
                              size: active ? 26 : 20,
                            ),
                            Text(
                              s.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  Marker(
                    point: center,
                    width: 110,
                    height: 36,
                    child: Chip(
                      avatar: const Icon(Icons.flag, size: 16),
                      label: Text('$activeRouteNo · 출도착', style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
