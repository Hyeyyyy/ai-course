import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'medication.dart';
import 'storage.dart';

void main() {
  runApp(const MedHelperApp());
}

const _primary = Color(0xFF4A90E2);
const _error = Color(0xFFE74C3C);

class MedHelperApp extends StatelessWidget {
  const MedHelperApp({super.key, this.storage});

  final MedStorage? storage;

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
        scaffoldBackgroundColor: const Color(0xFFF5F7FA),
        useMaterial3: true,
      ),
      home: HomePage(storage: storage ?? MedStorage()),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.storage});

  final MedStorage storage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Medication> _meds = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.storage.load().then((meds) {
      if (!mounted) return;
      setState(() {
        _meds = meds;
        _loading = false;
      });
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

  @override
  Widget build(BuildContext context) {
    final t = today();
    final todayMeds = _meds.where((m) => m.isDueOn(t)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('💊 복용 도우미', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: const Color(0xFFF5F7FA),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  _SectionTitle('📅 오늘 먹을 약 (${t.month}/${t.day} ${weekdayNames[t.weekday % 7]})'),
                  _Card(
                    child: todayMeds.isEmpty
                        ? const _EmptyText('오늘 먹을 약이 없습니다.')
                        : Column(
                            children: [
                              for (final m in todayMeds)
                                _MedTile(
                                  name: m.name,
                                  details: '${m.timesLabel}'
                                      '${m.dose.isNotEmpty ? ' (${m.dose})' : ''} · ${m.meal}',
                                ),
                            ],
                          ),
                  ),
                  const _SectionTitle('➕ 새 약 등록'),
                  _Card(child: MedForm(onSubmit: _add)),
                  _SectionTitle('📋 전체 목록 (${_meds.length})'),
                  _Card(
                    child: _meds.isEmpty
                        ? const _EmptyText('등록된 약이 없습니다.')
                        : Column(
                            children: [
                              for (final m in _meds)
                                _MedTile(
                                  name: m.name,
                                  details: '${m.dose.isNotEmpty ? '${m.dose} · ' : ''}'
                                      '${m.cycle.label} · ${m.timesLabel}\n'
                                      '${m.meal} · 시작 ${formatDate(m.startDate)}',
                                  trailing: TextButton(
                                    onPressed: () => _delete(m),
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1.5,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(padding: const EdgeInsets.all(15), child: child),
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
