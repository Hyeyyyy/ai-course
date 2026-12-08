import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:med_helper/main.dart';
import 'package:med_helper/medication.dart';

Medication med(Cycle c, DateTime start) => Medication(
      id: 1,
      name: 'x',
      dose: '',
      cycle: c,
      times: const [],
      meal: '식후',
      startDate: start,
    );

void main() {
  group('오늘 먹는 날 계산', () {
    // 2026-12-07은 월요일
    final mon = DateTime(2026, 12, 7);

    test('매일: 시작일부터 true, 시작일 전에는 false', () {
      final m = med(const Cycle.daily(), mon);
      expect(m.isDueOn(mon), isTrue);
      expect(m.isDueOn(mon.add(const Duration(days: 5))), isTrue);
      expect(m.isDueOn(DateTime(2026, 12, 6)), isFalse);
    });

    test('2일마다: 시작일, +2일은 true / +1일은 false', () {
      final m = med(const Cycle.everyN(2), mon);
      expect(m.isDueOn(mon), isTrue);
      expect(m.isDueOn(DateTime(2026, 12, 8)), isFalse);
      expect(m.isDueOn(DateTime(2026, 12, 9)), isTrue);
    });

    test('요일 지정(월·목)', () {
      final m = med(const Cycle.weekdays([1, 4]), DateTime(2026, 12, 1));
      expect(m.isDueOn(mon), isTrue); // 월
      expect(m.isDueOn(DateTime(2026, 12, 8)), isFalse); // 화
      expect(m.isDueOn(DateTime(2026, 12, 10)), isTrue); // 목
      expect(m.isDueOn(DateTime(2026, 12, 13)), isFalse); // 일
    });

    test('일요일은 0으로 처리', () {
      final m = med(const Cycle.weekdays([0]), DateTime(2026, 12, 1));
      expect(m.isDueOn(DateTime(2026, 12, 13)), isTrue);
    });

    test('월말·연말을 넘어가도 날 수가 맞다', () {
      final m = med(const Cycle.everyN(3), DateTime(2026, 12, 30));
      expect(m.isDueOn(DateTime(2027, 1, 2)), isTrue);
      expect(m.isDueOn(DateTime(2027, 1, 1)), isFalse);
    });

    test('JSON 저장 형식이 test.html과 같고 되돌릴 수 있다', () {
      final m = med(const Cycle.everyN(2), mon);
      final j = m.toJson();
      expect(j['startDate'], '2026-12-07');
      expect(j['cycle'], {'type': 'everyN', 'n': 2});
      final back = Medication.fromJson(j);
      expect(back.cycle.type, CycleType.everyN);
      expect(back.cycle.n, 2);
      expect(back.startDate, mon);
    });
  });

  group('화면', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    // 세로로 긴 화면을 써서 목록 전체가 한 번에 그려지게 한다.
    void tallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('이름 없이 등록하면 막는다', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(const MedHelperApp());
      await tester.pumpAndSettle();
      expect(find.text('등록된 약이 없습니다.'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('registerButton')));
      await tester.tap(find.byKey(const Key('registerButton')));
      await tester.pumpAndSettle();
      expect(find.text('이름을 입력하세요.'), findsOneWidget);
    });

    testWidgets('매일 약을 등록하면 오늘 목록과 전체 목록에 나오고 저장된다', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(const MedHelperApp());
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('nameField')), '비타민 D');
      await tester.enterText(find.byKey(const Key('doseField')), '1알');
      await tester.ensureVisible(find.byKey(const Key('registerButton')));
      await tester.tap(find.byKey(const Key('registerButton')));
      await tester.pumpAndSettle();

      expect(find.text('비타민 D'), findsNWidgets(2)); // 오늘 + 전체
      expect(find.text('오늘 먹을 약이 없습니다.'), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('meds'), contains('비타민 D'));
    });
  });
}
