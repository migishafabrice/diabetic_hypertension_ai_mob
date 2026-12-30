import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diacare/database/body_measurement_dao.dart';
import 'package:diacare/models/local_body_measurement.dart';

final bodyMeasurementProvider =
    StateNotifierProvider<BodyMeasurementNotifier, List<LocalBodyMeasurement>>(
  (ref) => BodyMeasurementNotifier(),
);

class BodyMeasurementNotifier extends StateNotifier<List<LocalBodyMeasurement>> {
  final BodyMeasurementDao _dao = BodyMeasurementDao();

  BodyMeasurementNotifier() : super([]);

  Future<void> addBodyMeasurement(LocalBodyMeasurement measurement) async {
    await _dao.insertMeasurement(measurement);
    await getBodyMeasurements(measurement.userid);
  }

  Future<void> getBodyMeasurements(int userId) async {
    final measurements = await _dao.getMeasurementsByUserId(userId);
    state = measurements;
  }

  Future<void> deleteBodyMeasurement(int entryId, int userId) async {
    await _dao.deleteMeasurement(entryId);
    await getBodyMeasurements(userId);
  }

  Future<void> updateBodyMeasurement(LocalBodyMeasurement measurement) async {
    await _dao.updateMeasurement(measurement);
    await getBodyMeasurements(measurement.userid);
  }

  void clearEntries() {
    state = [];
  }
}
