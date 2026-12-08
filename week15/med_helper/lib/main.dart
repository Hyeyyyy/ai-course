import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';

import 'gemma.dart';
import 'medication.dart';
import 'storage.dart';

void main() {
  runApp(const MedHelperApp());
}

// iOS 시스템 색상
const _blue = Color(0xFF007AFF);
const _green = Color(0xFF34C759);
const _red = Color(0xFFFF3B30);
const _bg = Color(0xFFF2F2F7); // grouped background
const _fill = Color(0xFFEFEFF4); // 입력 칸 바탕
const _label2 = Color(0xFF8E8E93); // secondary label
const _separator = Color(0xFFE5E5EA);

class MedHelperApp extends StatelessWidget {
  const MedHelperApp({super.key, this.storage, this.clock});

  final MedStorage? storage;

  /// 테스트에서 "오늘"과 "지금"을 바꿀 수 있게 한다.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '복용 도우미',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _blue, primary: _blue, error: _red),
        scaffoldBackgroundColor: _bg,
        platform: TargetPlatform.iOS, // iOS식 스크롤, 화면 전환
        splashFactory: NoSplash.splashFactory,
        useMaterial3: true,
      ),
      home: HomePage(storage: storage ?? MedStorage(), clock: clock ?? DateTime.now),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.storage, required this.clock});

  final MedStorage storage;
  final DateTime Function() clock;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Medication> _meds = [];
  TakenLog _taken = {};
  bool _loading = true;
  int _tab = 0;

  DateTime get _today {
    final n = widget.clock();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final meds = await widget.storage.load();
    final taken = await widget.storage.loadTaken();
    if (!mounted) return;
    setState(() {
      _meds = meds;
      _taken = taken;
      _loading = false;
    });
  }

  Future<void> _add(Medication m) async {
    setState(() => _meds = [..._meds, m]);
    await widget.storage.save(_meds);
  }

  Future<void> _delete(Medication m) async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('삭제할까요?'),
        content: Text('"${m.name}"을(를) 목록에서 지웁니다.'),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _meds = _meds.where((x) => x.id != m.id).toList());
    await widget.storage.save(_meds);
  }

  Future<void> _toggle(DoseItem d) async {
    HapticFeedback.selectionClick();
    setState(() => _taken = toggleTaken(_taken, _today, d.med.id, d.slot, widget.clock()));
    await widget.storage.saveTaken(_taken);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TodayView(doses: dosesOn(_meds, _today, _taken), today: _today, onToggle: _toggle),
      ManageView(meds: _meds, onAdd: _add, onDelete: _delete),
      HistoryView(meds: _meds, taken: _taken, today: _today),
    ];
    return Scaffold(
      body: _loading
          ? const Center(child: CupertinoActivityIndicator())
          : GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: IndexedStack(index: _tab, children: pages),
            ),
      bottomNavigationBar: CupertinoTabBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        activeColor: _blue,
        backgroundColor: const Color(0xF0F9F9F9),
        items: const [
          BottomNavigationBarItem(icon: Icon(CupertinoIcons.checkmark_circle), label: '오늘'),
          BottomNavigationBarItem(icon: Icon(Icons.medication_outlined), label: '약 관리'),
          BottomNavigationBarItem(icon: Icon(CupertinoIcons.calendar), label: '기록'),
        ],
      ),
    );
  }
}

String _dayLabel(DateTime d) => '${d.month}월 ${d.day}일 ${weekdayNames[d.weekday % 7]}요일';

/// iOS식 큰 제목이 있는 스크롤 화면.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        CupertinoSliverNavigationBar(
          largeTitle: Text(title),
          backgroundColor: _bg.withValues(alpha: 0.94),
          border: null,
          transitionBetweenRoutes: false,
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }
}

/// 1. 오늘 먹을 것: 시간대별로 묶고 하나씩 먹었음 체크.
class TodayView extends StatelessWidget {
  const TodayView({super.key, required this.doses, required this.today, required this.onToggle});

  final List<DoseItem> doses;
  final DateTime today;
  final void Function(DoseItem) onToggle;

  @override
  Widget build(BuildContext context) {
    final done = doses.where((d) => d.taken).length;
    final allDone = doses.isNotEmpty && done == doses.length;
    return _Page(
      title: '오늘',
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(_dayLabel(today), style: const TextStyle(color: _label2, fontSize: 15)),
        ),
        if (doses.isEmpty)
          const _Group(children: [_EmptyRow('오늘 먹을 약이 없습니다.')])
        else ...[
          _Group(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('$done / ${doses.length} 먹음',
                            key: const Key('todayProgress'),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        if (allDone)
                          const Text('오늘 다 먹었어요 🎉',
                              style: TextStyle(color: _green, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: done / doses.length,
                        minHeight: 8,
                        backgroundColor: _fill,
                        color: allDone ? _green : _blue,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          for (final slot in slotOrder)
            if (doses.any((d) => d.slot == slot))
              _Section(
                header: slot,
                child: _Group(
                  children: [
                    for (final d in doses.where((d) => d.slot == slot))
                      _DoseRow(key: Key('dose-${d.med.id}-${d.slot}'), dose: d, onTap: () => onToggle(d)),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

class _DoseRow extends StatelessWidget {
  const _DoseRow({super.key, required this.dose, required this.onTap});
  final DoseItem dose;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = dose;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: Icon(
                d.taken ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                key: ValueKey(d.taken),
                color: d.taken ? _green : const Color(0xFFC7C7CC),
                size: 28,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.med.name,
                      style: TextStyle(
                        fontSize: 17,
                        color: d.taken ? _label2 : Colors.black,
                        decoration: d.taken ? TextDecoration.lineThrough : null,
                      )),
                  const SizedBox(height: 2),
                  Text([if (d.med.dose.isNotEmpty) d.med.dose, d.med.meal].join(' · '),
                      style: const TextStyle(fontSize: 14, color: _label2)),
                ],
              ),
            ),
            if (d.taken)
              Text('${d.takenAt}', style: const TextStyle(color: _green, fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

/// 2. 약 관리: 등록 폼과 전체 목록.
class ManageView extends StatelessWidget {
  const ManageView({super.key, required this.meds, required this.onAdd, required this.onDelete});

  final List<Medication> meds;
  final Future<void> Function(Medication) onAdd;
  final void Function(Medication) onDelete;

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: '약 관리',
      children: [
        MedForm(onSubmit: onAdd),
        _Section(
          header: '등록된 약 ${meds.length}개',
          child: _Group(
            children: meds.isEmpty
                ? const [_EmptyRow('등록된 약이 없습니다.')]
                : [
                    for (final m in meds)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.name, style: const TextStyle(fontSize: 17)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${m.dose.isNotEmpty ? '${m.dose} · ' : ''}'
                                    '${m.cycle.label} · ${m.timesLabel}\n'
                                    '${m.meal} · ${formatDate(m.startDate)}부터',
                                    style: const TextStyle(fontSize: 14, color: _label2),
                                  ),
                                ],
                              ),
                            ),
                            CupertinoButton(
                              key: Key('delete-${m.id}'),
                              padding: const EdgeInsets.all(8),
                              minimumSize: Size.zero,
                              onPressed: () => onDelete(m),
                              child: const Icon(CupertinoIcons.trash, color: _red, size: 22),
                            ),
                          ],
                        ),
                      ),
                  ],
          ),
        ),
      ],
    );
  }
}

/// 3. 기록: 최근 14일 동안 먹은 것과 빠뜨린 것.
class HistoryView extends StatelessWidget {
  const HistoryView({super.key, required this.meds, required this.taken, required this.today});

  final List<Medication> meds;
  final TakenLog taken;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 14; i++) DateTime(today.year, today.month, today.day - i)];
    return _Page(
      title: '기록',
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 4),
          child: Text('최근 14일', style: TextStyle(color: _label2, fontSize: 15)),
        ),
        for (final day in days) _dayGroup(day),
      ],
    );
  }

  Widget _dayGroup(DateTime day) {
    final doses = dosesOn(meds, day, taken);
    final isToday = day == today;
    final done = doses.where((d) => d.taken).length;
    final color = doses.isEmpty
        ? _label2
        : done == doses.length
            ? _green
            : (isToday ? _blue : _red);
    return _Section(
      header: isToday ? '${_dayLabel(day)} · 오늘' : _dayLabel(day),
      trailing: doses.isEmpty
          ? null
          : Text('$done / ${doses.length}',
              style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
      child: _Group(
        children: doses.isEmpty
            ? const [_EmptyRow('먹을 약이 없던 날')]
            : [
                for (final d in doses)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          d.taken
                              ? CupertinoIcons.checkmark_circle_fill
                              : (isToday ? CupertinoIcons.circle : CupertinoIcons.xmark_circle_fill),
                          color: d.taken ? _green : (isToday ? const Color(0xFFC7C7CC) : _red),
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('${d.slot} · ${d.med.name}', style: const TextStyle(fontSize: 16)),
                        ),
                        Text(
                          d.taken ? '${d.takenAt}' : (isToday ? '아직' : '빠뜨림'),
                          style: TextStyle(
                              fontSize: 14,
                              color: d.taken ? _green : (isToday ? _label2 : _red)),
                        ),
                      ],
                    ),
                  ),
              ],
      ),
    );
  }
}

/// 새 약 등록 폼.
class MedForm extends StatefulWidget {
  const MedForm({super.key, required this.onSubmit});

  final Future<void> Function(Medication) onSubmit;

  @override
  State<MedForm> createState() => _MedFormState();
}

class _MedFormState extends State<MedForm> {
  final _name = TextEditingController();
  final _dose = TextEditingController();
  final _nDays = TextEditingController(text: '1');
  CycleType _cycle = CycleType.daily;
  final Set<int> _days = {};
  final Set<String> _times = {};
  String _meal = mealOptions.first;
  DateTime _start = today();
  String _err = '';

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _nDays.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    var picked = _start;
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => Container(
        height: 300,
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: CupertinoButton(
                  child: const Text('완료', style: TextStyle(fontWeight: FontWeight.w600)),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: _start,
                  minimumDate: DateTime(2000),
                  maximumDate: DateTime(2100),
                  dateOrder: DatePickerDateOrder.ymd,
                  onDateTimeChanged: (d) => picked = DateTime(d.year, d.month, d.day),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() => _start = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _err = '이름을 입력하세요.');
      return;
    }
    Cycle cycle;
    switch (_cycle) {
      case CycleType.daily:
        cycle = const Cycle.daily();
      case CycleType.everyN:
        final n = int.tryParse(_nDays.text.trim());
        if (n == null || n < 1) {
          setState(() => _err = 'N은 1 이상이어야 합니다.');
          return;
        }
        cycle = Cycle.everyN(n);
      case CycleType.weekdays:
        if (_days.isEmpty) {
          setState(() => _err = '요일을 선택하세요.');
          return;
        }
        cycle = Cycle.weekdays(weekdayOrder.where(_days.contains).toList());
    }
    final med = Medication(
      id: DateTime.now().millisecondsSinceEpoch,
      name: name,
      dose: _dose.text.trim(),
      cycle: cycle,
      times: timeSlots.where(_times.contains).toList(),
      meal: _meal,
      startDate: _start,
    );
    await widget.onSubmit(med);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _err = '';
      _photoMsg = '';
      _name.clear();
      _dose.clear();
      _nDays.text = '1';
      _cycle = CycleType.daily;
      _days.clear();
      _times.clear();
      _meal = mealOptions.first;
      _start = today();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"$name" 등록했습니다.'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ---- 사진으로 등록 (gemma4) ----
  bool _reading = false;
  String _photoMsg = '';
  bool _photoErr = false;

  Future<void> _fromPhoto(ImageSource source) async {
    FocusScope.of(context).unfocus();
    String? image;
    try {
      image = await pickAndShrinkImage(source);
    } catch (e) {
      setState(() {
        _photoMsg = '사진을 가져오지 못했습니다.';
        _photoErr = true;
      });
      return;
    }
    if (image == null) return; // 취소
    setState(() {
      _reading = true;
      _photoMsg = '읽는 중...';
      _photoErr = false;
    });
    MedDraft? draft;
    try {
      draft = await readLabel(image);
    } catch (_) {
      draft = null;
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      if (draft == null) {
        _photoMsg = '읽지 못했습니다. 직접 입력하거나 다시 찍어 주세요.';
        _photoErr = true;
        return;
      }
      _applyDraft(draft);
      _photoMsg = '읽은 내용을 칸에 채웠습니다. 맞는지 확인하고 등록을 누르세요.';
      _photoErr = false;
    });
  }

  /// 모델이 읽은 값으로 칸을 채운다. 읽지 못한 칸은 그대로 둔다. 저장은 사용자가 등록을 눌러야 한다.
  void _applyDraft(MedDraft d) {
    _err = '';
    _name.text = d.name;
    if (d.dose != null) _dose.text = d.dose!;
    final c = d.cycle;
    if (c != null) {
      _cycle = c.type;
      if (c.type == CycleType.everyN) _nDays.text = '${c.n}';
      if (c.type == CycleType.weekdays) {
        _days
          ..clear()
          ..addAll(c.days);
      }
    }
    if (d.times != null && d.times!.isNotEmpty) {
      _times
        ..clear()
        ..addAll(d.times!);
    }
    if (d.meal != null) _meal = d.meal!;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 사진으로 채우기
        _Section(
          header: '사진으로 채우기',
          footer: '약 봉투나 영양제 라벨을 찍으면 AI(gemma4)가 읽어 아래 칸을 채웁니다.',
          child: _Group(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _TonalButton(
                            key: const Key('cameraButton'),
                            icon: CupertinoIcons.camera_fill,
                            label: '사진 찍기',
                            onPressed: _reading ? null : () => _fromPhoto(ImageSource.camera),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _TonalButton(
                            key: const Key('galleryButton'),
                            icon: CupertinoIcons.photo_fill_on_rectangle_fill,
                            label: '앨범에서',
                            onPressed: _reading ? null : () => _fromPhoto(ImageSource.gallery),
                          ),
                        ),
                      ],
                    ),
                    if (_photoMsg.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            if (_reading) ...[
                              const CupertinoActivityIndicator(radius: 8),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(_photoMsg,
                                  key: const Key('photoMsg'),
                                  style: TextStyle(fontSize: 14, color: _photoErr ? _red : _blue)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 기본 정보
        _Section(
          header: '약 정보',
          child: _Group(
            children: [
              _FieldRow(
                label: '이름',
                child: CupertinoTextField.borderless(
                  key: const Key('nameField'),
                  controller: _name,
                  placeholder: '예: 비타민 D (필수)',
                  textAlign: TextAlign.right,
                  textInputAction: TextInputAction.next,
                  padding: EdgeInsets.zero,
                ),
              ),
              _FieldRow(
                label: '1회 양',
                child: CupertinoTextField.borderless(
                  key: const Key('doseField'),
                  controller: _dose,
                  placeholder: '예: 1알',
                  textAlign: TextAlign.right,
                  padding: EdgeInsets.zero,
                ),
              ),
              InkWell(
                onTap: _pickDate,
                child: _FieldRow(
                  label: '시작일',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(formatDate(_start), style: const TextStyle(fontSize: 17, color: _blue)),
                      const SizedBox(width: 4),
                      const Icon(CupertinoIcons.chevron_right, size: 16, color: Color(0xFFC7C7CC)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // 주기
        _Section(
          header: '복용 주기',
          child: _Group(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CupertinoSlidingSegmentedControl<CycleType>(
                      groupValue: _cycle,
                      onValueChanged: (v) => setState(() => _cycle = v ?? _cycle),
                      children: const {
                        CycleType.daily: Text('매일'),
                        CycleType.everyN: Text('N일마다'),
                        CycleType.weekdays: Text('요일 지정'),
                      },
                    ),
                    if (_cycle == CycleType.everyN)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          children: [
                            const Text('며칠마다', style: TextStyle(fontSize: 17)),
                            const Spacer(),
                            SizedBox(
                              width: 70,
                              child: CupertinoTextField(
                                key: const Key('nDaysField'),
                                controller: _nDays,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                textAlign: TextAlign.center,
                                decoration: BoxDecoration(
                                    color: _fill, borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text('일', style: TextStyle(fontSize: 17)),
                          ],
                        ),
                      ),
                    if (_cycle == CycleType.weekdays)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final d in weekdayOrder)
                              _CircleToggle(
                                label: weekdayNames[d]!,
                                selected: _days.contains(d),
                                onTap: () => setState(
                                    () => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 시간대, 식사
        _Section(
          header: '언제 먹나요',
          child: _Group(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in timeSlots)
                      _Pill(
                        label: s,
                        selected: _times.contains(s),
                        onTap: () =>
                            setState(() => _times.contains(s) ? _times.remove(s) : _times.add(s)),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: CupertinoSlidingSegmentedControl<String>(
                  groupValue: _meal,
                  onValueChanged: (v) => setState(() => _meal = v ?? _meal),
                  children: {for (final m in mealOptions) m: Text(m)},
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),
        SizedBox(
          height: 50,
          child: FilledButton(
            key: const Key('registerButton'),
            onPressed: _submit,
            style: FilledButton.styleFrom(
              backgroundColor: _blue,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('등록', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17)),
          ),
        ),
        if (_err.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_err,
                textAlign: TextAlign.center, style: const TextStyle(color: _red, fontSize: 14)),
          ),
      ],
    );
  }
}

// ---------------- iOS식 공통 부품 ----------------

/// 회색 머리글이 있는 묶음 (iOS 설정 앱의 섹션).
class _Section extends StatelessWidget {
  const _Section({required this.header, required this.child, this.footer, this.trailing});
  final String header;
  final String? footer;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 7),
            child: Row(
              children: [
                Expanded(
                  child: Text(header,
                      style: const TextStyle(fontSize: 13, color: _label2, letterSpacing: -0.08)),
                ),
                ?trailing,
              ],
            ),
          ),
          child,
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
              child: Text(footer!, style: const TextStyle(fontSize: 13, color: _label2)),
            ),
        ],
      ),
    );
  }
}

/// 흰 바탕의 둥근 묶음. 줄 사이에 얇은 구분선을 넣는다.
class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 0.5, thickness: 0.5, indent: 16, color: _separator),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 17))),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Text(text, style: const TextStyle(color: _label2, fontSize: 15)),
    );
  }
}

class _TonalButton extends StatelessWidget {
  const _TonalButton({super.key, required this.icon, required this.label, this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      onPressed: onPressed,
      color: const Color(0x1F007AFF),
      disabledColor: _fill,
      borderRadius: BorderRadius.circular(10),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: onPressed == null ? _label2 : _blue),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: onPressed == null ? _label2 : _blue)),
        ],
      ),
    );
  }
}

/// 시간대 고르기용 알약 모양 버튼.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? _blue : _fill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: selected ? Colors.white : Colors.black)),
      ),
    );
  }
}

/// 요일 고르기용 동그란 버튼 (iOS 알람의 반복 요일처럼).
class _CircleToggle extends StatelessWidget {
  const _CircleToggle({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: selected ? _blue : _fill, shape: BoxShape.circle),
        child: Text(label,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : Colors.black)),
      ),
    );
  }
}
