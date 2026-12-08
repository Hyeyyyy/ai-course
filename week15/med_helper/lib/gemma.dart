/// 실습 서버의 gemma4 호출. 13주차의 ask, parseJson, shrinkImage를 Dart로 옮겼다.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'medication.dart';

// 웹 배포에서는 같은 출처의 프록시를 사용한다. 앱은 실습 서버를 직접 호출한다.
const gemmaUrl = String.fromEnvironment(
  'GEMMA_URL',
  defaultValue: 'https://krchoi.com/gemma4/v1/chat/completions',
);

/// gemma4에게 글(과 사진)을 보내고 답 글을 받는다.
Future<String> ask(String prompt, {String? imageUrl, http.Client? client}) async {
  final content = <Map<String, dynamic>>[
    {'type': 'text', 'text': prompt},
    if (imageUrl != null) {'type': 'image_url', 'image_url': {'url': imageUrl}},
  ];
  final c = client ?? http.Client();
  try {
    final r = await c
        .post(
          Uri.parse(gemmaUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': 'gemma4',
            'messages': [
              {'role': 'user', 'content': content}
            ],
          }),
        )
        .timeout(const Duration(seconds: 120));
    if (r.statusCode != 200) throw Exception('gemma4 응답 ${r.statusCode}');
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return data['choices'][0]['message']['content'] as String;
  } finally {
    if (client == null) c.close();
  }
}

/// 모델 답에서 JSON을 꺼낸다. ```json ... ``` 블록이 있으면 그 안을 쓴다. 실패하면 null.
dynamic parseJson(String text) {
  final m = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(text);
  try {
    return jsonDecode(m != null ? m.group(1)! : text.trim());
  } catch (_) {
    return null;
  }
}

/// 사진을 찍거나 골라서 긴 쪽 1280px, JPEG 품질 85로 줄인 data URL을 돌려준다.
/// 취소하면 null.
Future<String?> pickAndShrinkImage(ImageSource source, {int maxSize = 1280}) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: maxSize.toDouble(),
    maxHeight: maxSize.toDouble(),
    imageQuality: 85,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final mime = file.mimeType ?? 'image/jpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

const labelPrompt = '''
이 사진은 약 봉투, 처방전 라벨, 또는 영양제 포장입니다.
사진에서 약(영양제) 하나의 복용 정보를 읽어 아래 JSON 하나로만 답하세요. 설명은 쓰지 마세요.
{"name": "약 이름", "dose": "1회 양 (예: 1정, 2캡슐)", "cycle": "daily 또는 everyN 또는 weekdays", "n": 2, "days": [1, 4], "times": ["아침", "점심", "저녁", "자기 전" 중 해당하는 것], "meal": "식전 또는 식후 또는 상관없음"}
규칙:
- "하루 3회"는 times를 ["아침","점심","저녁"]으로, "하루 1회"는 적힌 때가 없으면 ["아침"]으로 한다.
- "이틀에 한 번"은 cycle "everyN", n 2. "주 1회 월요일"은 cycle "weekdays", days [1] (0=일,1=월,...,6=토).
- 사진에서 읽을 수 없는 항목은 null로 둔다. 지어내지 않는다.
- 약 정보를 전혀 읽을 수 없으면 {"name": null} 로 답한다.''';

/// 모델이 읽은 값을 등록 칸에 채울 수 있는 모양으로 정리한 것.
class MedDraft {
  final String name;
  final String? dose;
  final Cycle? cycle;
  final List<String>? times;
  final String? meal;

  const MedDraft({required this.name, this.dose, this.cycle, this.times, this.meal});

  /// 모델 답(JSON)을 MedDraft로 바꾼다. 이름을 못 읽었으면 null.
  /// 모델이 형식을 조금 어겨도 (한국어 주기, 문자열 숫자 등) 최대한 받아들인다.
  static MedDraft? fromModel(dynamic json) {
    if (json is List && json.isNotEmpty) json = json.first;
    if (json is! Map) return null;
    final name = _str(json['name']);
    if (name == null) return null;

    Cycle? cycle;
    final c = _str(json['cycle']);
    final n = _int(json['n']);
    final days = (json['days'] is List)
        ? (json['days'] as List).map(_day).whereType<int>().toSet().toList()
        : <int>[];
    if (c == 'daily' || c == '매일') {
      cycle = const Cycle.daily();
    } else if (c == 'everyN' || (c != null && c.contains('일마다'))) {
      final nn = n ?? int.tryParse(RegExp(r'\d+').firstMatch(c ?? '')?.group(0) ?? '');
      if (nn != null && nn >= 1) cycle = Cycle.everyN(nn);
    } else if ((c == 'weekdays' || c == '요일') && days.isNotEmpty) {
      cycle = Cycle.weekdays(weekdayOrder.where(days.contains).toList());
    }

    List<String>? times;
    if (json['times'] is List) {
      final raw = (json['times'] as List).map((e) => e.toString().trim()).toList();
      times = timeSlots.where(raw.contains).toList();
    }

    final meal = _str(json['meal']);
    return MedDraft(
      name: name,
      dose: _str(json['dose']),
      cycle: cycle,
      times: times,
      meal: mealOptions.contains(meal) ? meal : null,
    );
  }

  static String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return (s.isEmpty || s == 'null') ? null : s;
  }

  static int? _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

  static int? _day(dynamic v) {
    if (v is num) return v.toInt() % 7;
    final s = v.toString().trim();
    final i = int.tryParse(s);
    if (i != null) return i % 7;
    for (final e in weekdayNames.entries) {
      if (s.startsWith(e.value)) return e.key;
    }
    return null;
  }
}

/// 사진(data URL)을 gemma4로 읽어 MedDraft를 만든다. 못 읽으면 null.
Future<MedDraft?> readLabel(String imageUrl, {http.Client? client}) async {
  final answer = await ask(labelPrompt, imageUrl: imageUrl, client: client);
  return MedDraft.fromModel(parseJson(answer));
}
