import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/bus_models.dart';
import 'services/bus_api_service.dart';
import 'services/bus_live_tracking_service.dart';
import 'models/gov_alert_models.dart';
import 'services/gov_alert_service.dart';
import 'widgets/bus_route_diagram.dart';
import 'widgets/korea_bus_map.dart';

void main() => runApp(const KongBusApp());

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
  final BusLiveTrackingService _tracker = BusLiveTrackingService();
  final GovAlertService _govAlerts = GovAlertService();
  List<GovAlertItem> _govItems = [];
  String _govRegion = '은평';
  final TextEditingController _searchCtrl = TextEditingController();

  int _tabIndex = 0;
  int _liveTick = 0;
  int _mapCountdown = 300;
  DateTime _lastMapSync = DateTime.now();
  bool _loading = true;
  String _statusBanner = '주변 정류장 스캔 중...';
  List<BusStop> _stops = BusApiService.presetStops;
  BusStop _selectedStop = BusApiService.presetStops.first;
  List<BusArrival> _arrivals = [];
  List<LatLng> _routePoints = [];
  List<BusVehicle> _vehicles = [];
  BusType? _typeFilter;
  List<BusAlertRule> _alerts = [];
  Timer? _secondTimer;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
    _govAlerts.initNotifications();
    _refreshGovAlerts();
    _scanNearby();
    _secondTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _liveTick += 1;
        _mapCountdown -= 1;
        if (_mapCountdown <= 0) {
          _mapCountdown = 300;
          _syncMapAndTracking();
        }
      });
      if (_liveTick % 60 == 0) _refreshGovAlerts();
      if (_liveTick % 30 == 0 && _tabIndex == 0) {
        _loadArrivals(_selectedStop, force: true);
      }
    });
  }

  @override
  void dispose() {
    _secondTimer?.cancel();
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
    if (!mounted) return;
    setState(() {
      _stops = found;
      _selectedStop = first;
      _statusBanner = first.distanceMeters != null
          ? 'GPS 스캔 완료 · ${first.name} (${first.distanceMeters!.round()}m) · 1초 갱신'
          : '빠른 정류장 모드 · 1초 갱신';
    });
    await _loadArrivals(first, force: true);
  }

  Future<void> _searchStops() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    final res = await _api.searchStops(q);
    if (!mounted) return;
    setState(() {
      _stops = res;
      _selectedStop = res.first;
      _statusBanner = '검색 결과 · ${res.length}개 정류장 · 1초 갱신';
    });
    await _loadArrivals(res.first, force: true);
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
      _liveTick = 0;
      _loading = false;
    });
    await _syncMapAndTracking();
  }

  Future<void> _syncMapAndTracking() async {
    final routeId = _arrivals.isNotEmpty ? _arrivals.first.routeId : '';
    final cityCode = _selectedStop.cityCode.isNotEmpty ? _selectedStop.cityCode : '11';
    final path = routeId.isNotEmpty
        ? await _tracker.fetchRoutePath(cityCode, routeId)
        : const <LatLng>[];
    final vehicles = routeId.isNotEmpty
        ? await _tracker.fetchVehicles(cityCode, routeId)
        : const <BusVehicle>[];
    if (!mounted) return;
    setState(() {
      if (path.isNotEmpty) _routePoints = path;
      _vehicles = vehicles;
      _lastMapSync = DateTime.now();
    });
  }


  Future<void> _refreshGovAlerts() async {
    final list = await _govAlerts.fetchLatestAlerts(regionFilter: _govRegion, notifyNew: true);
    if (!mounted) return;
    setState(() => _govItems = list);
  }

  String _formatLiveEta(int baseSeconds) {
    final rem = (baseSeconds - _liveTick).clamp(0, 99999);
    if (rem <= 30) return '곧 도착';
    return '${rem ~/ 60}분 ${rem % 60}초';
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
              Text('정류장: ${_selectedStop.name}'),
              const SizedBox(height: 8),
              TextField(
                controller: routeCtrl,
                decoration: const InputDecoration(
                  labelText: '버스 번호',
                  border: OutlineInputBorder(),
                ),
              ),
              DropdownButtonFormField<int>(
                value: mins,
                items: [1, 3, 5, 10]
                    .map((m) => DropdownMenuItem(value: m, child: Text('$m분 전')))
                    .toList(),
                onChanged: (v) => setModalState(() => mins = v ?? 3),
              ),
              SwitchListTile(
                title: const Text('하차 알림'),
                value: dropOff,
                onChanged: (v) => setModalState(() => dropOff = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
            FilledButton(
              onPressed: () {
                if (routeCtrl.text.trim().isEmpty) return;
                setState(() => _alerts.add(BusAlertRule(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      stopName: _selectedStop.name,
                      routeNo: routeCtrl.text.trim(),
                      triggerMinutes: mins,
                      isDropOffAlert: dropOff,
                    )));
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
            child: Text(
              _statusBanner,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onSubmitted: (_) => _searchStops(),
                decoration: InputDecoration(
                  hintText: '정류장명 또는 번호 검색',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _searchStops, child: const Text('검색')),
          ]),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _stops
                  .map((s) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.name),
                          selected: s.name == _selectedStop.name,
                          onSelected: (_) => _loadArrivals(s),
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              FilterChip(
                label: const Text('전체'),
                selected: _typeFilter == null,
                onSelected: (_) => setState(() => _typeFilter = null),
              ),
              ...BusType.values.where((t) => t != BusType.general).map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: FilterChip(
                        label: Text(BusApiTypeHelper.labelForType(t)),
                        selected: _typeFilter == t,
                        onSelected: (_) => setState(
                          () => _typeFilter = _typeFilter == t ? null : t,
                        ),
                      ),
                    ),
                  ),
            ]),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          else
            ...filtered.map((a) {
              final color = BusApiTypeHelper.colorForType(a.busType);
              final rem = (a.secondsRemaining - _liveTick).clamp(0, 99999);
              final eta = DateFormat('HH:mm').format(
                DateTime.now().add(Duration(seconds: rem)),
              );
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  onTap: () => _openAddAlertDialog(defaultRoute: a.routeNo),
                  leading: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      a.routeNo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(a.destination, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('혼잡도: ${a.congestion} · ${a.stopsRemaining}정거장 전 · $eta 도착'),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _formatLiveEta(a.secondsRemaining),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(a.rawStatus, style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAlertsTab() => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openAddAlertDialog(),
          icon: const Icon(Icons.notifications_active),
          label: const Text('알림 추가'),
        ),
        body: _alerts.isEmpty
            ? const Center(child: Text('등록된 버스 승·하차 알림이 없습니다.'))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _alerts.length,
                itemBuilder: (ctx, i) => Card(
                  child: SwitchListTile(
                    title: Text('${_alerts[i].routeNo}번 · ${_alerts[i].stopName}'),
                    subtitle: Text('${_alerts[i].triggerMinutes}분 전'),
                    value: _alerts[i].enabled,
                    onChanged: (v) {
                      setState(() => _alerts[i].enabled = v);
                      _saveAlerts();
                    },
                  ),
                ),
              ),
      );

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
          BusRouteDiagram(
            initialRouteNo: topRoute,
            currentStopName: _selectedStop.name,
            arrivals: _arrivals,
            liveTick: _liveTick,
          ),
          KoreaBusMap(
            selectedStop: _selectedStop,
            stops: _stops,
            routePoints: _routePoints,
            vehicles: _vehicles,
            activeRouteNo: topRoute,
            lastMapSync: _lastMapSync,
            secondsToNextSync: _mapCountdown,
            onSyncNow: () {
              _mapCountdown = 300;
              _scanNearby();
            },
            onSelectStop: (s) {
              _loadArrivals(s, force: true);
              setState(() => _tabIndex = 0);
            },
          ),
          _buildAlertsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.directions_bus), label: '주변 정류장'),
          NavigationDestination(icon: Icon(Icons.alt_route), label: '노선도'),
          NavigationDestination(icon: Icon(Icons.map), label: '지도'),
          NavigationDestination(icon: Icon(Icons.notifications), label: '알림'),
        ],
      ),
    );
  }
}
