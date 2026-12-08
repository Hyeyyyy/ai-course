// 실제 gemma4 서버에 테스트 사진을 보내 보는 확인용 테스트 (인터넷 필요).
// 실행: flutter test test_live
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:med_helper/gemma.dart';

void main() {
  final dir = Directory('../test-images');
  for (final f in dir.listSync().whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path))) {
    test(f.uri.pathSegments.last, () async {
      final url = 'data:image/jpeg;base64,${base64Encode(f.readAsBytesSync())}';
      final answer = await ask(labelPrompt, imageUrl: url);
      final d = MedDraft.fromModel(parseJson(answer));
      // ignore: avoid_print
      print('--- ${f.uri.pathSegments.last}\n모델 답: $answer\n'
          '채울 값: ${d == null ? '읽지 못했습니다' : 'name=${d.name}, dose=${d.dose}, '
              'cycle=${d.cycle?.label}, times=${d.times}, meal=${d.meal}'}');
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
