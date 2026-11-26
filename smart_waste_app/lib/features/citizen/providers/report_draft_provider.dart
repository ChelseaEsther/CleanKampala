import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

class ReportDraft {
  final XFile? photo;
  final LatLng? location;
  final double? gpsAccuracy; // metres, null if the pin was placed by hand
  final String? locationSource;
  final String placeName; // found automatically from OpenStreetMap
  final String landmark; // typed by the citizen
  final String contactName; // optional
  final String contactPhone; // optional
  final bool blocksAccess; // road, footway or drainage channel blocked
  final String? referenceId;
  final DateTime? reportedAt;

  const ReportDraft({
    this.photo,
    this.location,
    this.gpsAccuracy,
    this.locationSource,
    this.placeName = '',
    this.landmark = '',
    this.contactName = '',
    this.contactPhone = '',
    this.blocksAccess = false,
    this.referenceId,
    this.reportedAt,
  });

  ReportDraft copyWith({
    XFile? photo,
    bool clearPhoto = false,
    LatLng? location,
    double? gpsAccuracy,
    String? locationSource,
    bool clearAccuracy = false,
    String? placeName,
    String? landmark,
    String? contactName,
    String? contactPhone,
    bool? blocksAccess,
    String? referenceId,
    DateTime? reportedAt,
  }) {
    return ReportDraft(
      photo: clearPhoto ? null : (photo ?? this.photo),
      location: location ?? this.location,
      gpsAccuracy: clearAccuracy ? null : (gpsAccuracy ?? this.gpsAccuracy),
      locationSource: locationSource ?? this.locationSource,
      placeName: placeName ?? this.placeName,
      landmark: landmark ?? this.landmark,
      contactName: contactName ?? this.contactName,
      contactPhone: contactPhone ?? this.contactPhone,
      blocksAccess: blocksAccess ?? this.blocksAccess,
      referenceId: referenceId ?? this.referenceId,
      reportedAt: reportedAt ?? this.reportedAt,
    );
  }
}

class ReportDraftNotifier extends Notifier<ReportDraft> {
  @override
  ReportDraft build() => const ReportDraft();

  void setPhoto(XFile photo) => state = state.copyWith(photo: photo);

  void removePhoto() => state = state.copyWith(clearPhoto: true);

  void setLocation(
    LatLng location, {
    double? accuracy,
    required String source,
  }) {
    state = state.copyWith(
      location: location,
      gpsAccuracy: accuracy,
      locationSource: source,
      clearAccuracy: accuracy == null,
    );
  }

  void setPlaceName(String placeName) =>
      state = state.copyWith(placeName: placeName);

  void setLandmark(String landmark) =>
      state = state.copyWith(landmark: landmark);

  void setContact({required String name, required String phone}) =>
      state = state.copyWith(contactName: name, contactPhone: phone);

  void setBlocksAccess(bool value) =>
      state = state.copyWith(blocksAccess: value);

  void markSubmitted({
    required String referenceId,
    required DateTime reportedAt,
  }) {
    state = state.copyWith(referenceId: referenceId, reportedAt: reportedAt);
  }

  void reset() => state = const ReportDraft();
}

final reportDraftProvider =
  NotifierProvider<ReportDraftNotifier, ReportDraft>(ReportDraftNotifier.new);
