/// 약 한 개의 정보와 "오늘 먹는 날인가" 계산.
/// 데이터 모양은 test.html의 localStorage 형식과 같게 맞췄다.
library;

enum CycleType { daily, everyN, weekdays }

/// 요일 번호는 test.html과 같이 0=일, 1=월, ..., 6=토.
const Map<int, String> weekdayNames = {
  0: '일', 1: '월', 2: '화', 3: '수', 4: '목', 5: '금', 6: '토',
};

/// 화면에 보여 줄 요일 순서 (월 → 일).
const List<int> weekdayOrder = [1, 2, 3, 4, 5, 6, 0];

const List<String> timeSlots = ['아침', '점심', '저녁', '자기 전'];
const List<String> mealOptions = ['식전', '식후', '상관없음'];

class Cycle {
  final CycleType type;
  final int n; // everyN일 때만 사용
  final List<int> days; // weekdays일 때만 사용

  const Cycle.daily()
      : type = CycleType.daily,
        n = 1,
        days = const [];
  const Cycle.everyN(this.n)
      : type = CycleType.everyN,
        days = const [];
  const Cycle.weekdays(this.days)
      : type = CycleType.weekdays,
        n = 1;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        if (type == CycleType.everyN) 'n': n,
        if (type == CycleType.weekdays) 'days': days,
      };

  factory Cycle.fromJson(Map<String, dynamic> j) {
    switch (j['type']) {
      case 'everyN':
        return Cycle.everyN((j['n'] as num?)?.toInt() ?? 1);
      case 'weekdays':
        return Cycle.weekdays(
            ((j['days'] as List?) ?? []).map((e) => (e as num).toInt()).toList());
      default:
        return const Cycle.daily();
    }
  }

  String get label {
    switch (type) {
      case CycleType.daily:
        return '매일';
      case CycleType.everyN:
        return '$n일마다';
      case CycleType.weekdays:
        return weekdayOrder
            .where(days.contains)
            .map((d) => weekdayNames[d]!)
            .join(',');
    }
  }
}

class Medication {
  final int id;
  final String name;
  final String dose;
  final Cycle cycle;
  final List<String> times;
  final String meal;
  final DateTime startDate; // 날짜만 사용 (시각 무시)

  Medication({
    required this.id,
    required this.name,
    required this.dose,
    required this.cycle,
    required this.times,
    required this.meal,
    required this.startDate,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'dose': dose,
        'cycle': cycle.toJson(),
        'times': times,
        'meal': meal,
        'startDate': formatDate(startDate),
      };

  factory Medication.fromJson(Map<String, dynamic> j) => Medication(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String? ?? '',
        dose: j['dose'] as String? ?? '',
        cycle: Cycle.fromJson(Map<String, dynamic>.from(j['cycle'] as Map)),
        times: ((j['times'] as List?) ?? []).map((e) => e.toString()).toList(),
        meal: j['meal'] as String? ?? '상관없음',
        startDate: parseDate(j['startDate'] as String?) ?? today(),
      );

  /// 주어진 날짜(기본: 오늘)에 먹는 날인지.
  /// 시작일 전이면 false, 매일이면 true,
  /// N일마다는 (시작일부터 지난 날 수) % N == 0, 요일 지정은 요일 비교.
  bool isDueOn(DateTime day) {
    final diff = daysBetween(startDate, day);
    if (diff < 0) return false;
    switch (cycle.type) {
      case CycleType.daily:
        return true;
      case CycleType.everyN:
        return diff % cycle.n == 0;
      case CycleType.weekdays:
        return cycle.days.contains(day.weekday % 7); // Dart: 월=1..일=7 → 일=0
    }
  }

  String get timesLabel => times.isEmpty ? '없음' : times.join(', ');
}

/// 시간대를 고르지 않은 약은 이 묶음에 넣는다.
const String noTimeSlot = '시간 미정';

/// 화면에 보여 줄 시간대 순서.
const List<String> slotOrder = [...timeSlots, noTimeSlot];

/// 먹었음 기록: { '2026-12-08': { '<약 id>|<시간대>': '08:12' } }
typedef TakenLog = Map<String, Map<String, String>>;

String takenKey(int medId, String slot) => '$medId|$slot';

/// 하루에 먹어야 할 한 번 (약 하나 × 시간대 하나).
class DoseItem {
  final Medication med;
  final String slot;
  final String? takenAt; // 먹었으면 'HH:mm', 아니면 null

  const DoseItem(this.med, this.slot, this.takenAt);

  bool get taken => takenAt != null;
}

/// 그 날 먹어야 할 것 목록을 시간대 순서로 만든다.
List<DoseItem> dosesOn(List<Medication> meds, DateTime day, TakenLog log) {
  final dayLog = log[formatDate(day)] ?? const {};
  final items = <DoseItem>[];
  for (final slot in slotOrder) {
    for (final m in meds) {
      if (!m.isDueOn(day)) continue;
      final slots = m.times.isEmpty ? const [noTimeSlot] : m.times;
      if (!slots.contains(slot)) continue;
      items.add(DoseItem(m, slot, dayLog[takenKey(m.id, slot)]));
    }
  }
  return items;
}

/// 먹었음 체크를 켜거나 끈 새 기록을 돌려준다.
TakenLog toggleTaken(TakenLog log, DateTime day, int medId, String slot, DateTime now) {
  final date = formatDate(day);
  final next = {for (final e in log.entries) e.key: Map<String, String>.from(e.value)};
  final dayLog = next.putIfAbsent(date, () => {});
  final key = takenKey(medId, slot);
  if (dayLog.containsKey(key)) {
    dayLog.remove(key);
    if (dayLog.isEmpty) next.remove(date);
  } else {
    dayLog[key] =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }
  return next;
}

/// 오늘 날짜 (시각 0시).
DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// 두 날짜 사이의 날 수. 서머타임 영향을 피하려고 UTC 날짜로 계산한다.
int daysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

String formatDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? parseDate(String? s) {
  if (s == null) return null;
  final p = s.split('-');
  if (p.length != 3) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}
