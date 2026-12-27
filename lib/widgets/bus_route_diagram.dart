import 'package:flutter/material.dart';
import '../models/bus_models.dart';

class BusRouteDiagram extends StatefulWidget {
  final String initialRouteNo;
  final String currentStopName;
  final List<BusArrival> arrivals;
  final int liveTick;

  const BusRouteDiagram({
    super.key,
    required this.initialRouteNo,
    required this.currentStopName,
    required this.arrivals,
    required this.liveTick,
  });

  @override
  State<BusRouteDiagram> createState() => _BusRouteDiagramState();
}

class _BusRouteDiagramState extends State<BusRouteDiagram> {
  bool _reversed = false;
  late String _selectedRoute;

  static const Map<String, List<String>> _routeStopsMap = {
    '8774': ['구산동차고지', '구산사거리', '역촌역', '연신내역', '선일여고입구', '갈현동'],
    '702A': ['서오릉', '구산사거리', '연신내역', '불광역', '녹번역', '독립문역', '광화문', '종로1가'],
    '7720': ['구산동', '구산사거리', '응암역', '새절역', '가좌역', '연세대앞', '신촌기차역'],
    '9709': ['맥금동', '금촌역', '연신내역', '불광역', '녹번역', '서대문역', '광화문'],
    '은평03': ['구산동', '구산사거리', '연신내역', '선일여고입구', '갈현초교'],
  };

  @override
  void initState() {
    super.initState();
    _selectedRoute = _routeStopsMap.containsKey(widget.initialRouteNo)
        ? widget.initialRouteNo
        : '8774';
  }

  @override
  Widget build(BuildContext context) {
    final baseStops = _routeStopsMap[_selectedRoute] ?? _routeStopsMap['8774']!;
    final stops = _reversed ? baseStops.reversed.toList() : baseStops;
    final color = BusApiTypeHelper.colorForRoute(_selectedRoute);

    final matched = widget.arrivals.where((a) => a.routeNo == _selectedRoute).toList();
    final activeArrival = matched.isNotEmpty ? matched.first : null;
    final currentIdx = stops.indexWhere(
      (s) => s.contains(widget.currentStopName) || widget.currentStopName.contains(s),
    );
    final anchorIdx = currentIdx >= 0 ? currentIdx : stops.length - 1;
    final remSec = activeArrival == null
        ? 0
        : (activeArrival.secondsRemaining - widget.liveTick).clamp(0, 9999);
    final stopsBefore = activeArrival == null ? 1 : activeArrival.stopsRemaining.clamp(0, stops.length - 1);
    final busIdx = (anchorIdx - stopsBefore).clamp(0, stops.length - 1);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _routeStopsMap.keys.map((r) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(r),
                  selected: r == _selectedRoute,
                  onSelected: (_) => setState(() => _selectedRoute = r),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
                      child: Text(_selectedRoute, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${stops.first} → ${stops.last}', style: const TextStyle(fontWeight: FontWeight.w600))),
                    IconButton.filledTonal(
                      onPressed: () => setState(() => _reversed = !_reversed),
                      icon: const Icon(Icons.swap_vert),
                    ),
                  ],
                ),
                if (activeArrival != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '실시간 추적 · ${remSec ~/ 60}분 ${remSec % 60}초 남음 · 다음 정류장 ${stops[anchorIdx]}',
                    style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700),
                  ),
                ],
                const Divider(height: 24),
                ...List.generate(stops.length, (i) {
                  final s = stops[i];
                  final isCurrent = i == anchorIdx;
                  final hasBus = i == busIdx;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 44,
                        child: Column(
                          children: [
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: isCurrent ? 16 : 12,
                                  height: isCurrent ? 16 : 12,
                                  decoration: BoxDecoration(
                                    color: isCurrent ? color : Colors.white,
                                    border: Border.all(color: color, width: 3),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                if (hasBus)
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                    child: const Icon(Icons.directions_bus, size: 14, color: Colors.white),
                                  ),
                              ],
                            ),
                            if (i < stops.length - 1)
                              Container(width: 3, height: 38, color: color.withValues(alpha: 0.45)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: Row(
                            children: [
                              Text(s, style: TextStyle(fontSize: 15, fontWeight: isCurrent || hasBus ? FontWeight.bold : FontWeight.normal)),
                              if (hasBus) ...[
                                const SizedBox(width: 8),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text('$_selectedRoute 버스 위치', style: const TextStyle(fontSize: 11)),
                                ),
                              ] else if (isCurrent) ...[
                                const SizedBox(width: 8),
                                const Text('현재 선택 정류장', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class BusApiTypeHelper {
  static Color colorForType(BusType t) {
    switch (t) {
      case BusType.trunk: return const Color(0xFF1D4ED8);
      case BusType.branch: return const Color(0xFF15803D);
      case BusType.express: return const Color(0xFFDC2626);
      case BusType.circular: return const Color(0xFFD97706);
      case BusType.town: return const Color(0xFF0D9488);
      case BusType.general: return const Color(0xFF475569);
    }
  }

  static String labelForType(BusType t) {
    switch (t) {
      case BusType.trunk: return '간선';
      case BusType.branch: return '지선';
      case BusType.express: return '광역';
      case BusType.circular: return '순환';
      case BusType.town: return '마을';
      case BusType.general: return '일반';
    }
  }

  static Color colorForRoute(String route) {
    if (route.startsWith('은평')) return colorForType(BusType.town);
    if (route.startsWith('9')) return colorForType(BusType.express);
    if (route.length >= 4) return colorForType(BusType.branch);
    return colorForType(BusType.trunk);
  }
}
