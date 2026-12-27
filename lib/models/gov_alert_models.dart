class GovAlertItem {
  final String id;
  final String source;
  final String region;
  final String severity;
  final String message;
  final DateTime issuedAt;

  const GovAlertItem({
    required this.id,
    required this.source,
    required this.region,
    required this.severity,
    required this.message,
    required this.issuedAt,
  });
}
