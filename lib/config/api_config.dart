class ApiConfig {
  static const String dataGoKrKey = String.fromEnvironment('DATA_GO_KR_KEY', defaultValue: '');
  static const String tagoStopBase = 'https://apis.data.go.kr/1613000/BusSttnInfoInqireService';
  static const String tagoArrivalBase = 'https://apis.data.go.kr/1613000/ArvlInfoInqireService';
}
