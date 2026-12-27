enum BusType { trunk, branch, express, circular, town, general }

class BusStop {
  final String nodeId;
  final String cityCode;
  final String name;
  final String arsId;
  final double lat;
  final double lng;
  final double? distanceMeters;

  const BusStop({
    required this.nodeId,
    required this.cityCode,
    required this.name,
    this.arsId = '',
    this.lat = 0,
    this.lng = 0,
    this.distanceMeters,
  });
}

class BusArrival {
  final String routeNo;
  final String routeId;
  final BusType busType;
  final String destination;
  final int stopsRemaining;
  final int secondsRemaining;
  final String congestion;
  final bool isLowFloor;
  final bool isLastBus;
  final String rawStatus;
  final bool isFallback;

  const BusArrival({
    required this.routeNo,
    this.routeId = '',
    required this.busType,
    required this.destination,
    required this.stopsRemaining,
    required this.secondsRemaining,
    required this.congestion,
    this.isLowFloor = false,
    this.isLastBus = false,
    this.rawStatus = '',
    this.isFallback = false,
  });

  String get formattedEta {
    if (secondsRemaining <= 45) return '곧 도착';
    final min = secondsRemaining ~/ 60;
    final sec = secondsRemaining % 60;
    if (min >= 60) {
      return '${min ~/ 60}시간 ${min % 60}분';
    }
    return sec > 0 ? '${min}분 ${sec}초' : '${min}분';
  }
}

class BusAlertRule {
  final String id;
  final String stopName;
  final String routeNo;
  final int triggerMinutes;
  final bool isDropOffAlert;
  bool enabled;

  BusAlertRule({
    required this.id,
    required this.stopName,
    required this.routeNo,
    required this.triggerMinutes,
    this.isDropOffAlert = false,
    this.enabled = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'stopName': stopName,
        'routeNo': routeNo,
        'triggerMinutes': triggerMinutes,
        'isDropOffAlert': isDropOffAlert,
        'enabled': enabled,
      };

  factory BusAlertRule.fromJson(Map<String, dynamic> m) => BusAlertRule(
        id: m['id'] as String,
        stopName: m['stopName'] as String,
        routeNo: m['routeNo'] as String,
        triggerMinutes: m['triggerMinutes'] as int,
        isDropOffAlert: (m['isDropOffAlert'] as bool?) ?? false,
        enabled: (m['enabled'] as bool?) ?? true,
      );
}

class BusVehicle {
  final String vehicleNo;
  final String nodeId;
  final String nodeName;
  final int nodeOrder;
  final double lat;
  final double lng;

  const BusVehicle({
    required this.vehicleNo,
    required this.nodeId,
    required this.nodeName,
    required this.nodeOrder,
    required this.lat,
    required this.lng,
  });
}
