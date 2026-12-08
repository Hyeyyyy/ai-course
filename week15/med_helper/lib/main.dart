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

const _primary = Color(0xFF4A90E2);
const _error = Color(0xFFE74C3C);
const _bg = Color(0xFFF5F7FA);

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
        colorScheme: ColorScheme.fromSeed(seedColor: _primary, primary: _primary),
        scaffoldBackgroundColor: _bg,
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('삭제할까요?'),
        content: Text('"${m.name}"을(를) 목록에서 지웁니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _error),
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
      appBar: AppBar(
        title: const Text('💊 복용 도우미', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: _bg,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: IndexedStack(index: _tab, children: pages),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today), label: '오늘'),
          NavigationDestination(icon: Icon(Icons.medication), label: '약 관리'),
          NavigationDestination(icon: Icon(Icons.history), label: '기록'),
        ],
      ),
    );
  }
}

String _dayLabel(DateTime d) => '${d.month}/${d.day} (${weekdayNames[d.weekday % 7]})';

/// 1. 오늘 먹을 것: 시간대별로 묶고 하나씩 먹었음 체크.
class TodayView extends StatelessWidget {
  const TodayView({super.key, required this.doses, required this.today, required this.onToggle});

  final List<DoseItem> doses;
  final DateTime today;
  final void Function(DoseItem) onToggle;

  @override
  Widget build(BuildContext context) {
    final done = doses.where((d) => d.taken).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _SectionTitle('📅 오늘 먹을 약 · ${_dayLabel(today)}'),
        if (doses.isEmpty)
          const _Card(child: _EmptyText('오늘 먹을 약이 없습니다.'))
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('$done / ${doses.length} 먹음',
                key: const Key('todayProgress'),
                style: const TextStyle(fontWeight: FontWeight.bold, color: _primary)),
          ),
          for (final slot in slotOrder)
            if (doses.any((d) => d.slot == slot)) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(slot, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              _Card(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final d in doses.where((d) => d.slot == slot))
                      CheckboxListTile(
                        key: Key('dose-${d.med.id}-${d.slot}'),
                        value: d.taken,
                        onChanged: (_) => onToggle(d),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(d.med.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              decoration: d.taken ? TextDecoration.lineThrough : null,
                              color: d.taken ? Colors.grey : null,
                            )),
                        subtitle: Text(
                            [if (d.med.dose.isNotEmpty) d.med.dose, d.med.meal].join(' · ')),
                        secondary: d.taken
                            ? Text('${d.takenAt} 먹음',
                                style: const TextStyle(color: Colors.green, fontSize: 12))
                            : null,
                      ),
                  ],
                ),
              ),
            ],
        ],
      ],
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        const _SectionTitle('➕ 새 약 등록'),
        _Card(child: MedForm(onSubmit: onAdd)),
        _SectionTitle('📋 전체 목록 (${meds.length})'),
        _Card(
          child: meds.isEmpty
              ? const _EmptyText('등록된 약이 없습니다.')
              : Column(
                  children: [
                    for (final m in meds)
                      _MedTile(
                        name: m.name,
                        details: '${m.dose.isNotEmpty ? '${m.dose} · ' : ''}'
                            '${m.cycle.label} · ${m.timesLabel}\n'
                            '${m.meal} · 시작 ${formatDate(m.startDate)}',
                        trailing: TextButton(
                          onPressed: () => onDelete(m),
                          style: TextButton.styleFrom(
                            foregroundColor: _error,
                            backgroundColor: const Color(0xFFFFEDED),
                          ),
                          child: const Text('삭제'),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        const _SectionTitle('🗓️ 최근 14일 기록'),
        for (final day in days) _dayCard(day),
      ],
    );
  }

  Widget _dayCard(DateTime day) {
    final doses = dosesOn(meds, day, taken);
    final isToday = day == today;
    final done = doses.where((d) => d.taken).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(isToday ? '${_dayLabel(day)} 오늘' : _dayLabel(day),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const Spacer(),
                if (doses.isNotEmpty)
                  Text('$done / ${doses.length}',
                      style: TextStyle(
                          color: done == doses.length ? Colors.green : (isToday ? _primary : _error),
                          fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 4),
            if (doses.isEmpty)
              const _EmptyText('먹을 약이 없던 날')
            else
              for (final d in doses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    d.taken
                        ? '✅ ${d.slot} ${d.med.name} (${d.takenAt})'
                        : (isToday ? '⬜ ${d.slot} ${d.med.name} 아직' : '❌ ${d.slot} ${d.med.name} 빠뜨림'),
                    style: TextStyle(
                        fontSize: 13,
                        color: d.taken ? Colors.black87 : (isToday ? Colors.black54 : _error)),
                  ),
                ),
          ],
        ),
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _start = picked);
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
      SnackBar(content: Text('"$name" 등록했습니다.'), duration: const Duration(seconds: 2)),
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
        const Text('📷 약 봉투나 라벨 사진으로 채우기',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                key: const Key('cameraButton'),
                onPressed: _reading ? null : () => _fromPhoto(ImageSource.camera),
                icon: const Icon(Icons.photo_camera),
                label: const Text('사진 찍기'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                key: const Key('galleryButton'),
                onPressed: _reading ? null : () => _fromPhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('앨범에서'),
              ),
            ),
          ],
        ),
        if (_photoMsg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                if (_reading) ...[
                  const SizedBox(
                      width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(_photoMsg,
                      key: const Key('photoMsg'),
                      style: TextStyle(fontSize: 13, color: _photoErr ? _error : _primary)),
                ),
              ],
            ),
          ),
        const Divider(height: 24),
        const _Label('이름 *'),
        TextField(
          key: const Key('nameField'),
          controller: _name,
          decoration: const InputDecoration(
              hintText: '예: 비타민 D', border: OutlineInputBorder(), isDense: true),
          textInputAction: TextInputAction.next,
        ),
        const _Label('1회 양'),
        TextField(
          key: const Key('doseField'),
          controller: _dose,
          decoration: const InputDecoration(
              hintText: '예: 1알', border: OutlineInputBorder(), isDense: true),
        ),
        const _Label('주기'),
        SegmentedButton<CycleType>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: CycleType.daily, label: Text('매일')),
            ButtonSegment(value: CycleType.everyN, label: Text('N일마다')),
            ButtonSegment(value: CycleType.weekdays, label: Text('요일 지정')),
          ],
          selected: {_cycle},
          onSelectionChanged: (s) => setState(() => _cycle = s.first),
        ),
        if (_cycle == CycleType.everyN) ...[
          const _Label('며칠마다?'),
          TextField(
            key: const Key('nDaysField'),
            controller: _nDays,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
                suffixText: '일마다', border: OutlineInputBorder(), isDense: true),
          ),
        ],
        if (_cycle == CycleType.weekdays) ...[
          const _Label('요일 선택'),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final d in weekdayOrder)
                FilterChip(
                  label: Text(weekdayNames[d]!),
                  selected: _days.contains(d),
                  onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
                ),
            ],
          ),
        ],
        const _Label('시간대'),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final s in timeSlots)
              FilterChip(
                label: Text(s),
                selected: _times.contains(s),
                onSelected: (v) => setState(() => v ? _times.add(s) : _times.remove(s)),
              ),
          ],
        ),
        const _Label('식사 관계'),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [for (final m in mealOptions) ButtonSegment(value: m, label: Text(m))],
          selected: {_meal},
          onSelectionChanged: (s) => setState(() => _meal = s.first),
        ),
        const _Label('시작일'),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today, size: 18),
          label: Text(formatDate(_start)),
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('registerButton'),
          onPressed: _submit,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: const Text('등록', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        if (_err.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_err, style: const TextStyle(color: _error, fontSize: 13)),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 16, bottom: 10),
      padding: const EdgeInsets.only(bottom: 5),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _primary, width: 2)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(15)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1.5,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
    );
  }
}

class _EmptyText extends StatelessWidget {
  const _EmptyText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xFF888888)));
  }
}

class _MedTile extends StatelessWidget {
  const _MedTile({required this.name, required this.details, this.trailing});
  final String name;
  final String details;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 3, offset: Offset(0, 1))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 2),
                Text(details, style: const TextStyle(fontSize: 13, color: Color(0xFF666666))),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
