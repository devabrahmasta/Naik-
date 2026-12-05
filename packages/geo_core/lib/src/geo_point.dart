/// A WGS84 position. [ele] is metres, null when unknown.
class GeoPoint {
  final double lat;
  final double lon;
  final double? ele;
  final DateTime? time;

  const GeoPoint(this.lat, this.lon, [this.ele, this.time]);

  @override
  String toString() => 'GeoPoint($lat, $lon, $ele)';
}
