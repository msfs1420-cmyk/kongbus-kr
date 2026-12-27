import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/bus_models.dart';
import '../services/bus_api_service.dart';

class KoreaBusMap extends StatelessWidget {
  final BusStop selectedStop;
  final List<BusStop> stops;
  final List<LatLng> routePoints;
  final List<BusVehicle> vehicles;
  final String activeRouteNo;
  final DateTime lastMapSync;
  final int secondsToNextSync;
  final VoidCallback onSyncNow;
  final ValueChanged<BusStop> onSelectStop;

  const KoreaBusMap({
    super.key,
    required this.selectedStop,
    required this.stops,
    required this.routePoints,
    required this.vehicles,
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

    final fallbackLine = stops.where((s) => s.lat != 0 && s.lng != 0).isNotEmpty
        ? stops
            .where((s) => s.lat != 0 && s.lng != 0)
            .map((s) => LatLng(s.lat, s.lng))
            .toList()
        : BusApiService.presetStops
            .map((s) => LatLng(s.lat, s.lng))
            .toList();
    final polyline = routePoints.length >= 2 ? routePoints : fallbackLine;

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
                  '차량 ${vehicles.length}대 · 5분 맵동기화 $syncLabel (다음 ${secondsToNextSync ~/ 60}:${(secondsToNextSync % 60).toString().padLeft(2, '0')})',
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
              initialZoom: 14,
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
                  Polyline(
                    points: polyline,
                    strokeWidth: 4.5,
                    color: const Color(0xFF15803D),
                  ),
                ],
              ),
              MarkerLayer(
                markers: [
                  ...BusApiService.presetStops.map((s) {
                    final active = s.name == selectedStop.name;
                    return Marker(
                      point: LatLng(s.lat, s.lng),
                      width: 84,
                      height: 42,
                      child: GestureDetector(
                        onTap: () => onSelectStop(s),
                        child: Column(
                          children: [
                            Icon(
                              Icons.location_on,
                              color: active
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF1D4ED8),
                              size: 22,
                            ),
                            Text(
                              s.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  ...vehicles.map(
                    (v) => Marker(
                      point: LatLng(v.lat, v.lng),
                      width: 112,
                      height: 44,
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF111827),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$activeRouteNo · ${v.vehicleNo}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.directions_bus,
                            color: Color(0xFF15803D),
                            size: 18,
                          ),
                        ],
                      ),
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
