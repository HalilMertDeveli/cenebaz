import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/course.dart';
import 'practice.dart';
import 'progress.dart';

// "Konu oturdu mu?": on the exam paths a lesson counts as done only when its
// questions were answered right on the first try often enough. Below the mark
// the learner gets a short "bir tur daha" with the questions they missed and
// their rule cards; the path does not move on until a round reaches the mark.
//
// Each lesson also starts with a short warm-up from lessons done before, and
// every unit shows how well its lessons sit (the best first-try score of each).

/// First-try score a lesson needs on a mastery path.
const masteryPercent = 80;

/// Courses whose lessons have the mastery gate.
const masteryCourses = {'exam_yds'};

/// Warm-up questions at the start of a lesson.
const warmupSize = 3;

bool masteryOn(String? courseId) => courseId != null && masteryCourses.contains(courseId);

/// Exercise types a warm-up may use: quick, graded, no audio or typing.
const _warmupTypes = {ExerciseType.choice, ExerciseType.fillBlank};

/// Up to [warmupSize] questions from the lessons before [nodeId]: done ones
/// of its own unit first, then of the unit before. None for the first lesson.
List<LessonItem> warmupItems(Course course, String nodeId, bool Function(String) isDone, [Random? random]) {
  final r = random ?? Random();
  final units = course.units;
  final at = units.indexWhere((u) => u.nodes.any((n) => n.id == nodeId));
  if (at < 0) return const [];
  final own = units[at].nodes;
  final before = own.takeWhile((n) => n.id != nodeId);
  final earlier = [
    ...before.toList().reversed,
    if (at > 0) ...units[at - 1].nodes.reversed,
  ].where((n) => n.type == NodeType.lesson && n.id != nodeId && isDone(n.id));
  final pool = <LessonItem>[];
  for (final n in earlier.take(3)) {
    // Short questions only: a reading passage is too long for a warm-up.
    pool.addAll(
      lessonItems(n).where((it) => _warmupTypes.contains(it.ex.type) && (it.ex.passage ?? '').isEmpty),
    );
  }
  pool.shuffle(r);
  return pool.take(warmupSize).toList();
}

/// First-try score of a lesson round: the share of [items] answered right
/// the first time they came up. Items that are not graded do not count.
int firstTryPercent(Iterable<LessonItem> items, Map<String, bool> firstTry) {
  var asked = 0;
  var right = 0;
  for (final it in items) {
    if (ungradedTypes.contains(it.ex.type)) continue;
    final ok = firstTry[it.key];
    if (ok == null) continue;
    asked++;
    if (ok) right++;
  }
  return asked == 0 ? 100 : (right * 100 / asked).round();
}

/// Best first-try score per lesson, kept on the device.
class MasteryScores extends Notifier<Map<String, int>> {
  static const key = 'mastery_v1';

  @override
  Map<String, int> build() {
    final raw = ref.watch(prefsProvider).getString(key);
    if (raw == null) return const {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
    } on FormatException {
      return const {};
    }
  }

  /// Keeps [percent] for [nodeId] when it beats the best so far.
  void record(String nodeId, int percent) {
    if ((state[nodeId] ?? -1) >= percent) return;
    state = {...state, nodeId: percent};
    ref.read(prefsProvider).setString(key, jsonEncode(state));
  }
}

final masteryProvider = NotifierProvider<MasteryScores, Map<String, int>>(MasteryScores.new);

/// How well a unit's lessons sit: the average best first-try score of its
/// lessons (a lesson not tried yet counts 0). Null when none was tried.
int? unitMastery(Unit unit, Map<String, int> scores) {
  final lessons = unit.nodes.where((n) => n.type == NodeType.lesson).toList();
  if (lessons.isEmpty || !lessons.any((n) => scores.containsKey(n.id))) return null;
  final sum = lessons.fold(0, (a, n) => a + (scores[n.id] ?? 0));
  return (sum / lessons.length).round();
}

/// Lessons added to a unit after it shipped (`"inserted": true`) that the
/// learner is already past: a later step of the same unit is done. They are
/// marked done (no XP), so finished units and sections stay at 100 % and the
/// path does not send anyone back. They can still be opened and practised.
List<String> insertedLessonsBehind(Course course, Progress p) => [
  for (final u in course.units)
    for (final (i, n) in u.nodes.indexed)
      if (n.inserted && !p.isDone(n.id) && u.nodes.skip(i + 1).any((later) => p.isDone(later.id))) n.id,
];
