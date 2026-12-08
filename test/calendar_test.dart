// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carrot_stride/step_calendar.dart';
import 'package:carrot_stride/stride_ui.dart';
import 'package:carrot_stride/rules.dart';

void main() {
  testWidgets('calendar changes months and shows recorded daily totals', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: strideTheme(),
        home: StepCalendar(
          today: DateTime(2026, 12, 8),
          started: DateTime(2026, 11),
          readMonth: (month) async => month.month == 12 ? {8: 7432} : {30: 345},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('7,432 steps'), findsOneWidget);
    expect(find.text('7,432'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('345 steps'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('Deep Impact remains readable for existing saves and is retired', () {
    expect(umaById('deep-impact').retired, isTrue);
    expect(catalog.where((uma) => !uma.retired).length, 24);
  });
}
