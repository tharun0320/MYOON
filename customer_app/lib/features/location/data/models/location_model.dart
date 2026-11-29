import 'package:flutter/foundation.dart';

@immutable
class LocationModel {
  final double? latitude;
  final double? longitude;
  final String? city;
  final String? area;
  final String? address;

  const LocationModel({
    this.latitude,
    this.longitude,
    this.isPreview = false,
    this.city,
    this.area,
    this.address,
  });

  /// Labels a development choice ("· Preview"); its coordinates still count.
  final bool isPreview;
  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude!.abs() <= 90 &&
      longitude!.abs() <= 180;
  String get displayAddress =>
      '$_displayAddress${isPreview ? ' · Preview' : ''}';
  String get _displayAddress {
    if (area != null && city != null) {
      return '$area, $city';
    } else if (city != null) {
      return city!;
    } else if (area != null) {
      return area!;
    } else if (address != null) {
      return address!;
    }
    return 'Unknown Location';
  }

  Map<String, dynamic> toJson() {
    return {
      'isPreview': isPreview,
      'latitude': latitude,
      'longitude': longitude,
      'city': city,
      'area': area,
      'address': address,
    };
  }

  factory LocationModel.fromJson(Map<String, dynamic> json) {
    return LocationModel(
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      isPreview: json['isPreview'] == true,
      city: json['city'] as String?,
      area: json['area'] as String?,
      address: json['address'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationModel &&
        other.isPreview == isPreview &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.city == city &&
        other.area == area &&
        other.address == address;
  }

  @override
  int get hashCode =>
      Object.hash(latitude, longitude, city, area, address, isPreview);
}
