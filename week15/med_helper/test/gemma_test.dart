import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:med_helper/gemma.dart';
import 'package:med_helper/medication.dart';

void main() {
  group('parseJson', () {
    test('```json 블록 안을 꺼낸다', () {
      expect(parseJson('읽었습니다.\n```json\n{"name": "비타민 D"}\n```'), {'name': '비타민 D'});
    });
    test('블록 없이 JSON만 와도 된다', () {
      expect(parseJson(' {"a": 1} '), {'a': 1});
    });
    test('JSON이 아니면 null', () {
      expect(parseJson('사진을 읽을 수 없습니다.'), isNull);
    });
  });

  group('MedDraft.fromModel', () {
    test('정상 형식', () {
      final d = MedDraft.fromModel({
        'name': '철분제', 'dose': '1정', 'cycle': 'everyN', 'n': 2,
        'times': ['저녁', '아침'], 'meal': '식후',
      })!;
      expect(d.name, '철분제');
      expect(d.dose, '1정');
      expect(d.cycle!.type, CycleType.everyN);
      expect(d.cycle!.n, 2);
      expect(d.times, ['아침', '저녁']); // 시간대 순서로 정리
      expect(d.meal, '식후');
    });

    test('요일을 글자로 줘도 받아들인다', () {
      final d = MedDraft.fromModel({'name': 'A', 'cycle': 'weekdays', 'days': ['목', '월요일']})!;
      expect(d.cycle!.days, [1, 4]);
    });

    test('한국어 주기 "3일마다"', () {
      final d = MedDraft.fromModel({'name': 'A', 'cycle': '3일마다'})!;
      expect(d.cycle!.n, 3);
    });

    test('모르는 값은 비워 둔다 (칸을 바꾸지 않음)', () {
      final d = MedDraft.fromModel(
          {'name': 'A', 'dose': null, 'cycle': null, 'times': ['새벽'], 'meal': '공복'})!;
      expect(d.dose, isNull);
      expect(d.cycle, isNull);
      expect(d.times, isEmpty);
      expect(d.meal, isNull);
    });

    test('이름을 못 읽었거나 JSON이 아니면 null ("읽지 못했습니다")', () {
      expect(MedDraft.fromModel({'name': null}), isNull);
      expect(MedDraft.fromModel(null), isNull);
      expect(MedDraft.fromModel('글'), isNull);
    });
  });

  test('ask: 13주차와 같은 주소·형식으로 보내고 답 글을 돌려준다', () async {
    late Map<String, dynamic> sent;
    final client = MockClient((req) async {
      expect(req.url.toString(), 'https://krchoi.com/gemma4/v1/chat/completions');
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'choices': [
              {'message': {'content': '```json\n{"name":"오메가3","cycle":"daily","times":["저녁"]}\n```'}}
            ]
          })),
          200,
          headers: {'content-type': 'application/json'});
    });
    final d = await readLabel('data:image/jpeg;base64,AAAA', client: client);
    expect(sent['model'], 'gemma4');
    final content = sent['messages'][0]['content'] as List;
    expect(content[0]['type'], 'text');
    expect(content[1]['image_url']['url'], 'data:image/jpeg;base64,AAAA');
    expect(d!.name, '오메가3');
    expect(d.times, ['저녁']);
  });

  test('ask: 서버 오류면 예외 (화면에는 "읽지 못했습니다")', () async {
    final client = MockClient((_) async => http.Response('err', 500));
    expect(() => ask('x', client: client), throwsException);
  });
}
