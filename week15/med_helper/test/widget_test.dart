import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Icons;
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

  group('먹었음 체크와 기록 (3단계)', () {
    final mon = DateTime(2026, 12, 7);
    final vitD = Medication(
        id: 1, name: '비타민 D', dose: '1알', cycle: const Cycle.daily(),
        times: const ['아침'], meal: '식후', startDate: mon);
    final iron = Medication(
        id: 2, name: '철분제', dose: '', cycle: const Cycle.everyN(2),
        times: const ['아침', '저녁'], meal: '식전', startDate: mon);
    final noTime = Medication(
        id: 3, name: '유산균', dose: '', cycle: const Cycle.daily(),
        times: const [], meal: '상관없음', startDate: mon);

    test('시간대 순서로 묶고, 시간대가 없으면 "시간 미정"에 넣는다', () {
      final d = dosesOn([noTime, iron, vitD], mon, {});
      expect(d.map((x) => '${x.slot}:${x.med.name}').toList(),
          ['아침:철분제', '아침:비타민 D', '저녁:철분제', '시간 미정:유산균']);
    });

    test('먹는 날이 아닌 약은 빠진다 (2일마다 약은 다음 날 없음)', () {
      final d = dosesOn([vitD, iron], DateTime(2026, 12, 8), {});
      expect(d.map((x) => x.med.name).toList(), ['비타민 D']);
    });

    test('체크하면 시각이 남고, 다시 누르면 지워진다', () {
      var log = toggleTaken({}, mon, 1, '아침', DateTime(2026, 12, 7, 8, 5));
      expect(log, {'2026-12-07': {'1|아침': '08:05'}});
      expect(dosesOn([vitD], mon, log).single.takenAt, '08:05');
      log = toggleTaken(log, mon, 1, '아침', DateTime(2026, 12, 7, 9));
      expect(log, isEmpty);
    });

    test('다음 날이 되면 체크가 비어 있다', () {
      final log = toggleTaken({}, mon, 1, '아침', DateTime(2026, 12, 7, 8));
      expect(dosesOn([vitD], DateTime(2026, 12, 8), log).single.taken, isFalse);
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

    Future<void> openManage(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.medication_outlined));
      await tester.pumpAndSettle();
    }

    testWidgets('이름 없이 등록하면 막는다', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(const MedHelperApp());
      await tester.pumpAndSettle();
      expect(find.text('오늘 먹을 약이 없습니다.'), findsOneWidget);

      await openManage(tester);
      expect(find.text('등록된 약이 없습니다.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('registerButton')));
      await tester.tap(find.byKey(const Key('registerButton')));
      await tester.pumpAndSettle();
      expect(find.text('이름을 입력하세요.'), findsOneWidget);
    });

    testWidgets('등록 → 오늘 탭에 나오고 → 체크하면 저장된다', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(const MedHelperApp());
      await tester.pumpAndSettle();

      await openManage(tester);
      await tester.enterText(find.byKey(const Key('nameField')), '비타민 D');
      await tester.enterText(find.byKey(const Key('doseField')), '1알');
      await tester.tap(find.text('아침'));
      await tester.ensureVisible(find.byKey(const Key('registerButton')));
      await tester.tap(find.byKey(const Key('registerButton')));
      await tester.pumpAndSettle();
      expect(find.text('비타민 D'), findsOneWidget); // 전체 목록

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('meds'), contains('비타민 D'));

      await tester.tap(find.byIcon(CupertinoIcons.checkmark_circle));
      await tester.pumpAndSettle();
      expect(find.text('0 / 1 먹음'), findsOneWidget);
      await tester.tap(find.text('비타민 D'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 1 먹음'), findsOneWidget);
      expect(prefs.getString('taken'), contains('|아침'));
    });

    testWidgets('저장된 기록이 다시 켜도 남아 있고 기록 탭에 빠뜨림이 나온다', (tester) async {
      tallScreen(tester);
      SharedPreferences.setMockInitialValues({
        'meds': '[{"id":1,"name":"비타민 D","dose":"1알","cycle":{"type":"daily"},'
            '"times":["아침"],"meal":"식후","startDate":"2026-12-06"}]',
        'taken': '{"2026-12-07":{"1|아침":"08:10"}}',
      });
      await tester.pumpWidget(MedHelperApp(clock: () => DateTime(2026, 12, 8, 10)));
      await tester.pumpAndSettle();
      expect(find.text('0 / 1 먹음'), findsOneWidget); // 오늘(12/8)은 아직

      await tester.tap(find.byIcon(CupertinoIcons.calendar));
      await tester.pumpAndSettle();
      expect(find.text('아침 · 비타민 D'), findsNWidgets(3)); // 12/8, 12/7, 12/6
      expect(find.text('아직'), findsOneWidget); // 12/8
      expect(find.text('08:10'), findsOneWidget); // 12/7
      expect(find.text('빠뜨림'), findsOneWidget); // 12/6
    });
  });
}
