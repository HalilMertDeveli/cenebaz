// LGS "Neden yanlış?": assets/option_glosses/lgs.json sits beside the YDS
// file and is merged by the same loader, so every LGS path choice question
// gets each option's Turkish and the trap it sets.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/option_glosses.dart';
import 'package:lingora/models/course.dart';

Map<String, Exercise> _lgsChoices() {
  final questions = <String, Exercise>{};
  for (final path in ['assets/courses/exam_lgs.json', 'assets/courses/exam_lgs/02_ikinci_donem.json']) {
    final j = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    for (final u in j['units'] as List) {
      for (final n in (u as Map)['nodes'] as List) {
        final node = PathNode.fromJson(n as Map<String, dynamic>);
        for (final (i, ex) in node.exercises.indexed) {
          if (ex.type == ExerciseType.choice) questions['${node.id}#$i'] = ex;
        }
      }
    }
  }
  return questions;
}

/// A bundle that serves only the real gloss files and their manifest.
class _GlossBundle extends CachingAssetBundle {
  static const _files = ['assets/option_glosses/lgs.json', 'assets/option_glosses/yds.json'];

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      final manifest = {
        for (final f in _files)
          f: [
            {'asset': f},
          ],
      };
      return const StandardMessageCodec().encodeMessage(manifest)!;
    }
    final bytes = File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }
}

void main() {
  test('the LGS file explains every option of every LGS path choice question', () {
    final file =
        jsonDecode(File('assets/option_glosses/lgs.json').readAsStringSync()) as Map<String, dynamic>;
    final glosses = OptionGlosses(file['items'] as Map<String, dynamic>);
    final questions = _lgsChoices();
    expect(questions.length, greaterThanOrEqualTo(400));
    expect(glosses.length, questions.length);
    for (final MapEntry(:key, value: ex) in questions.entries) {
      final g = glosses.of(key, ex.options.length);
      expect(g, isNotNull, reason: key);
      for (var i = 0; i < ex.options.length; i++) {
        final why = g!.whyOf(i);
        expect(why, startsWith(i == ex.answerIndex ? 'Doğru: ' : 'Olmaz: '), reason: '$key/$i');
        expect(why!.length, lessThanOrEqualTo(120), reason: '$key/$i');
        expect(g.trOf(i), isNotNull, reason: '$key/$i');
        expect(g.trOf(i)!.length, lessThanOrEqualTo(140), reason: '$key/$i');
      }
    }
  });

  test('the loader picks up lgs.json next to yds.json', () async {
    final glosses = await loadOptionGlosses(_GlossBundle());
    final ex = _lgsChoices()['ls1u1l2#1']!;
    expect(glosses.of('ls1u1l2#1', ex.options.length)!.whyOf(ex.answerIndex!), startsWith('Doğru'));
    expect(glosses.of('ys1u1l1#0', 5), isNotNull);
  });
}
