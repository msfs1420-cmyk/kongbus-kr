import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/bus_models.dart';
import 'services/bus_api_service.dart';
import 'widgets/bus_route_diagram.dart';

void main() {
  runApp(const KongBusApp());
}

class KongBusApp extends StatelessWidget {
  const KongBusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '콩버스 · 실시간 버스',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1D4ED8),
        scaffoldBackgroundColor: const Color(0xFFF6F7FB),
      ),
      home: const KongBusHomePage(),
    );
  }
}

class KongBusHomePage extends StatefulWidget {
  const KongBusHomePage({super.key});

  @override
  State<KongBusHomePage> createState() => _KongBusHomePageState();
}

class _KongBusHomePageState extends State<KongBusHomePage> {
  final BusApiService _api = BusApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  int _tabIndex = 0;
  bool _loading = true;
  String _statusBanner = '주변 정류장 스캔 중...';
  List<BusStop> _stops = BusApiService.presetStops;
  BusStop _selectedStop = BusApiService.presetStops.first;
  List<BusArrival> _arrivals = [];
  BusType? _typeFilter;
  List<BusAlertRule> _alerts = [];
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
    _scanNearby();
    _autoTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _tabIndex == 0) {
        _loadArrivals(_selectedStop, force: true);
      }
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('kongbus_alerts');
    if (raw != null) {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => BusAlertRule.fromJson(e as Map<String, dynamic>))
          .toList();
      if (mounted) setState(() => _alerts = list);
    }
  }

  Future<void> _saveAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'kongbus_alerts',
      jsonEncode(_alerts.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _scanNearby() async {
    setState(() => _loading = true);
    final found = await _api.findNearbyStops();
    final first = found.isNotEmpty ? found.first : BusApiService.presetStops.first;
    final hasGps = first.distanceMeters != null;
    if (!mounted) return;
    setState(() {
      _stops = found;
      _selectedStop = first;
      _statusBanner = hasGps
          ? 'GPS 스캔 완료 · 가장 가까운 정류장 (${first.distanceMeters!.round()}m)'
          : '빠른 정류장 모드 · 검색 또는 정류장 칩 선택';
    });
    await _loadArrivals(first, force: true);
  }

  Future<void> _searchStops() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    final res = await _api.searchStops(q);
    final first = res.first;
    if (!mounted) return;
    setState(() {
      _stops = res;
      _selectedStop = first;
      _statusBanner = '검색 결과 · ${res.length}개 정류장';
    });
    await _loadArrivals(first, force: true);
  }

  Future<void> _loadArrivals(BusStop stop, {bool force = false}) async {
    setState(() {
      _selectedStop = stop;
      _loading = true;
    });
    final list = await _api.fetchArrivals(stop, force: force);
    if (!mounted) return;
    setState(() {
      _arrivals = list;
      _loading = false;
    });
  }

  void _openAddAlertDialog({String? defaultRoute}) {
    final routeCtrl = TextEditingController(text: defaultRoute ?? '8774');
    int mins = 3;
    bool dropOff = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('버스 도착 · 하차 알림 추가'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('정류장: ${_selectedStop.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              TextField(
                controller: routeCtrl,
                decoration: const InputDecoration(
                  labelText: '버스 번호 (예: 8774, 702A)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: mins,
                decoration: const InputDecoration(
                  labelText: '알림 시점',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1분 전 / 곧 도착')),
                  DropdownMenuItem(value: 3, child: Text('3분 전')),
                  DropdownMenuItem(value: 5, child: Text('5분 전')),
                  DropdownMenuItem(value: 10, child: Text('10분 전')),
                ],
                onChanged: (v) => setModalState(() => mins = v ?? 3),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('하차 전 정류장 알림 모드'),
                value: dropOff,
                onChanged: (v) => setModalState(() => dropOff = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
            FilledButton(
              onPressed: () {
                final r = routeCtrl.text.trim();
                if (r.isEmpty) return;
                setState(() {
                  _alerts.add(
                    BusAlertRule(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      stopName: _selectedStop.name,
                      routeNo: r,
                      triggerMinutes: mins,
                      isDropOffAlert: dropOff,
                    ),
                  );
                });
                _saveAlerts();
                Navigator.pop(ctx);
              },
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNearbyTab() {
    final filtered = _typeFilter == null
        ? _arrivals
        : _arrivals.where((a) => a.busType == _typeFilter).toList();

    return RefreshIndicator(
      onRefresh: () => _loadArrivals(_selectedStop, force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(_statusBanner, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _searchStops(),
                  decoration: InputDecoration(
                    hintText: '정류장명 또는 정류장 번호 검색',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searchStops,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('검색'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _stops.map((s) {
                final selected = s.nodeId == _selectedStop.nodeId && s.name == _selectedStop.name;
                final distText = s.distanceMeters != null
                    ? ' (${s.distanceMeters!.round()}m)'
                    : (s.arsId.isNotEmpty ? ' · ${s.arsId}' : '');
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${s.name}$distText'),
                    selected: selected,
                    onSelected: (_) => _loadArrivals(s),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('전체'),
                  selected: _typeFilter == null,
                  onSelected: (_) => setState(() => _typeFilter = null),
                ),
                const SizedBox(width: 6),
                ...BusType.values.where((t) => t != BusType.general).map(
                      (t) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(BusApiTypeHelper.labelForType(t)),
                          selected: _typeFilter == t,
                          onSelected: (_) => setState(() => _typeFilter = _typeFilter == t ? null : t),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (filtered.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('선택한 조건에 맞는 도착 예정 버스가 없습니다.'))))
          else
            ...filtered.map((a) {
              final badgeColor = BusApiTypeHelper.colorForType(a.busType);
              final etaTime = DateFormat('HH:mm').format(DateTime.now().add(Duration(seconds: a.secondsRemaining)));
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                elevation: 0.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _openAddAlertDialog(defaultRoute: a.routeNo),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(10)),
                          child: Text(a.routeNo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(BusApiTypeHelper.labelForType(a.busType), style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 12)),
                                  if (a.isLowFloor) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(6)),
                                      child: const Text('저상', style: TextStyle(fontSize: 11, color: Color(0xFF0369A1), fontWeight: FontWeight.w600)),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(a.destination, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                              const SizedBox(height: 3),
                              Text('혼잡도: ${a.congestion} · ${a.stopsRemaining}정거장 전 · $etaTime 도착', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(a.formattedEta, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            Text(a.rawStatus, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAlertsTab() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddAlertDialog(),
        icon: const Icon(Icons.notifications_active),
        label: const Text('버스 알림 추가'),
      ),
      body: _alerts.isEmpty
          ? const Center(child: Text('등록된 버스 승·하차 알림이 없습니다.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _alerts.length,
              itemBuilder: (ctx, i) {
                final item = _alerts[i];
                return Card(
                  child: SwitchListTile(
                    title: Text('${item.routeNo}번 · ${item.stopName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${item.isDropOffAlert ? "하차 알림" : "도착 알림"} · ${item.triggerMinutes}분 전'),
                    value: item.enabled,
                    onChanged: (v) {
                      setState(() => item.enabled = v);
                      _saveAlerts();
                    },
                    secondary: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        setState(() => _alerts.removeAt(i));
                        _saveAlerts();
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topRoute = _arrivals.isNotEmpty ? _arrivals.first.routeNo : '8774';
    return Scaffold(
      appBar: AppBar(
        title: const Text('콩버스 · 실시간 버스', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [TextButton(onPressed: _scanNearby, child: const Text('재스캔'))],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildNearbyTab(),
          BusRouteDiagram(initialRouteNo: topRoute, currentStopName: _selectedStop.name),
          _buildAlertsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.directions_bus), label: '주변 정류장'),
          NavigationDestination(icon: Icon(Icons.alt_route), label: '노선도'),
          NavigationDestination(icon: Icon(Icons.notifications), label: '알림'),
        ],
      ),
    );
  }
}
