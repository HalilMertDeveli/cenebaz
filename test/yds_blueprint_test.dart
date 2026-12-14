// A full YDS mock follows the real exam's layout (assets/exams/yds.json
// "blueprint", taken from ÖSYM's 2013–2026 papers): 6 vocabulary, 10 grammar,
// 10 cloze, 10 sentence completion, 6 translation, 20 reading, 5 dialogue,
// 4 restatement, 4 paragraph completion, 5 irrelevant sentence, in that order.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/exam_path.dart';
import 'package:lingora/models/course.dart';
import 'package:lingora/models/exam.dart';

import 'study_test.dart' show readCourse;

void main() {
  final course = readCourse('exam_yds');
  final exam = Exam.fromJson(
    jsonDecode(File('assets/exams/yds.json').readAsStringSync()) as Map<String, dynamic>,
  );

  test('the blueprint is the 80-question ÖSYM layout', () {
    expect(exam.blueprint.map((p) => p.count).toList(), [6, 10, 10, 10, 3, 3, 20, 5, 4, 4, 5]);
    expect(exam.blueprintSize, 80);
  });

  test('every part names units that exist and has enough questions for a full mock', () {
    final ids = course.units.map((u) => u.id).toList();
    for (final part in exam.blueprint) {
      final units = ids.where(part.covers).toList();
      expect(units, isNotEmpty, reason: part.label);
    }
    final qs = blueprintQuestions(course, exam.blueprint, Random(1));
    expect(qs, hasLength(80));
    expect(qs.map((q) => q.id).toSet(), hasLength(80), reason: 'no question twice');
    expect(qs.every((q) => q.options.length == 5), isTrue);
  });

  test('a full mock asks the parts in order; a section mock still mixes its own units', () {
    final full = course.allNodes.firstWhere((n) => n.type == NodeType.mock && n.size == 80);
    final section = sectionOf(course, full)!;
    final qs = mockQuestions(section, full, bank: exam, course: course, random: Random(2));
    expect(qs, hasLength(80));
    Unit unitOf(ExamQuestion q) =>
        course.units.firstWhere((u) => u.nodes.any((n) => q.id.startsWith('${n.id}#')));
    var at = 0;
    for (final part in exam.blueprint) {
      for (final q in qs.skip(at).take(part.count)) {
        expect(part.covers(unitOf(q).id), isTrue, reason: '${part.label}: ${q.id}');
      }
      at += part.count;
    }
    // A smaller mock is unchanged: it does not use the blueprint.
    final small = course.allNodes.firstWhere((n) => n.type == NodeType.mock && n.size == 20);
    expect(mockQuestions(sectionOf(course, small)!, small, bank: exam, course: course), hasLength(20));
  });
}
