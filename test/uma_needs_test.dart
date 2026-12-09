import 'package:carrot_stride/rules.dart';
import 'package:carrot_stride/uma_needs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every Uma gets all four needs over four consecutive days', () {
    for (final uma in catalog) {
      final needs = [
        for (var day = 30; day <= 34; day++)
          dailyUmaNeed(uma.id, DateTime(2026, 12, day)),
      ];
      expect(needs.take(4).toSet(), UmaNeed.values.toSet(), reason: uma.id);
      expect(needs.last, needs.first, reason: uma.id);
    }
  });

  test('needs stay stable for a day and can differ between Umas', () {
    final morning = DateTime(2026, 12, 9);
    final evening = DateTime(2026, 12, 9, 23, 59, 59);
    final needs = <UmaNeed>{};
    for (final uma in catalog) {
      final need = dailyUmaNeed(uma.id, morning);
      expect(dailyUmaNeed(uma.id, evening), need, reason: uma.id);
      needs.add(need);
    }
    expect(needs.length, greaterThan(1));
  });
}
