import 'dart:io';
import 'package:flutter/services.dart';
import 'package:health/health.dart';
import 'rules.dart';

enum StepMode { none, health, phone }

class StepSource {
  final _health = Health();
  static const _phone = MethodChannel('carrot_stride/steps');
  static const _types = [HealthDataType.STEPS];
  static const _access = [HealthDataAccess.READ];

  Future<void> startPhone(DateTime day, int credited) async {
    await _phoneCall<void>('enable', {
      'day': dayKey(day),
      'credited': credited,
    });
  }

  Future<Map<String, int>> phoneTotals({bool resume = true}) async {
    if (resume) await _phoneCall<void>('resume');
    return Map<String, int>.from(await _phoneCall<Map>('totals') ?? {});
  }

  Future<void> stopPhone() => _phoneCall<void>('stop');

  Future<T?> _phoneCall<T>(
    String method, [
    Map<String, Object>? arguments,
  ]) async {
    try {
      return await _phone.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw StateError(
        error.message ?? 'The phone step sensor is unavailable.',
      );
    }
  }

  Future<void> connect() async {
    await _health.configure();
    if (Platform.isAndroid && !await _health.isHealthConnectAvailable()) {
      throw StateError(
        'Health Connect is unavailable. Install or update it in Google Play or Android settings.',
      );
    }
    if (!await _health.requestAuthorization(_types, permissions: _access)) {
      throw StateError(
        'Step access is required. Check your health permissions.',
      );
    }
  }

  Future<int?> read(DateTime date, DateTime now) async {
    await _health.configure();
    final start = calendarDay(date);
    final tomorrow = calendarDay(date, 1);
    final end = tomorrow.isBefore(now) ? tomorrow : now;
    if (!end.isAfter(start)) return 0;
    return _health.getTotalStepsInInterval(
      start,
      end,
      includeManualEntry: false,
    );
  }
}
