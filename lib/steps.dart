import 'dart:io';
import 'package:health/health.dart';
import 'rules.dart';

class StepSource {
  final _health = Health();
  static const _types = [HealthDataType.STEPS];
  static const _access = [HealthDataAccess.READ];

  Future<void> connect() async {
    await _health.configure();
    if (Platform.isAndroid && !await _health.isHealthConnectAvailable()) {
      throw StateError('Health Connect is unavailable. Install or update it in Google Play or Android settings.');
    }
    if (!await _health.requestAuthorization(_types, permissions: _access)) {
      throw StateError('Step access is required. Check your health permissions.');
    }
  }

  Future<int?> read(DateTime date, DateTime now) async {
    await _health.configure();
    final start = calendarDay(date);
    final tomorrow = calendarDay(date, 1);
    final end = tomorrow.isBefore(now) ? tomorrow : now;
    if (!end.isAfter(start)) return 0;
    return _health.getTotalStepsInInterval(start, end, includeManualEntry: false);
  }
}
