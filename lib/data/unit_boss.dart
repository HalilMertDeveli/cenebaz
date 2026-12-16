import 'dart:math';

import '../models/course.dart';
import 'practice.dart';
import 'progress.dart';

/// Ünite boss'u: once every lesson of a unit is done, the path offers a short
/// timed challenge on the unit (docs: "Eğlence", Çenebaz 0.1.2).
///
/// * [bossSize] questions, the learner's own misses first, then choice and
///   fill-in questions from the unit's latest lessons.
/// * [bossSeconds] per question ([bossSecondsKid] in Çocuk modu).
/// * [bossPassCorrect] right answers win the unit badge and [bossXp] (the
///   first time). Losing costs nothing: no hearts, no penalty, try again.
///
/// A beaten boss is saved like a finished step, as [bossNodeId] in the
/// progress' completed nodes, so it syncs with the rest of the progress.

const bossSize = 5;
const bossPassCorrect = 4;
const bossSeconds = 20;
const bossSecondsKid = 30;
const bossXp = 20;

/// The progress key of [unitId]'s boss.
String bossNodeId(String unitId) => 'boss_$unitId';

/// Whether [id] is a boss key (not a path node).
bool isBossId(String id) => id.startsWith('boss_');

/// Question types a boss asks: quick to answer against a clock.
const bossTypes = {ExerciseType.choice, ExerciseType.fillBlank};

/// Asked only when the unit has too few [bossTypes] questions.
const _fallbackTypes = {ExerciseType.select};

List<PathNode> _lessons(Unit unit) => unit.nodes.where((n) => n.type == NodeType.lesson).toList();

/// Whether the path shows [unit]'s boss: the unit has lessons and all are done.
bool bossReady(Unit unit, Progress p) {
  final lessons = _lessons(unit);
  return lessons.isNotEmpty && lessons.every((n) => p.isDone(n.id));
}

/// Whether [unit]'s boss was beaten (its badge is earned).
bool bossBeaten(Unit unit, Progress p) => p.isDone(bossNodeId(unit.id));

/// Units whose badge is earned, in course order.
List<Unit> bossBadges(Course course, Progress p) => [
  for (final u in course.units)
    if (bossBeaten(u, p)) u,
];

bool _askable(Exercise ex, Set<ExerciseType> types) =>
    types.contains(ex.type) &&
    (ex.passage ?? '').trim().isEmpty &&
    switch (ex.type) {
      ExerciseType.choice => ex.answerIndex != null && ex.options.length >= 2,
      ExerciseType.fillBlank => (ex.text ?? '').contains('___') && ex.wordChoices.length >= 2,
      ExerciseType.select => ex.choices.length >= 2,
      _ => false,
    };

/// The boss questions of [unit] (with its lessons' exercises loaded):
///
/// 1. questions the learner missed before, most missed first: the mistakes
///    notebook (latest first), then misses of the unit's tests ([testMisses],
///    key → times wrong) and wrong answers not yet in the notebook;
/// 2. then choice and fill-in questions from the latest lessons, one per
///    lesson in turn, newest lesson first.
///
/// At most [bossSize]; fewer only when the unit has fewer such questions.
List<LessonItem> bossItems(Unit unit, Progress p, {Map<String, int> testMisses = const {}, Random? random}) {
  final r = random ?? Random();
  final lessons = _lessons(unit);
  final byKey = {
    for (final n in lessons)
      for (final it in lessonItems(n)) it.key: it,
  };
  final picked = <String, LessonItem>{};
  void take(Iterable<String> keys, Set<ExerciseType> types) {
    for (final k in keys) {
      if (picked.length >= bossSize) return;
      final it = byKey[k];
      if (it != null && _askable(it.ex, types)) picked.putIfAbsent(k, () => it);
    }
  }

  List<String> byCount(Map<String, int> counts) {
    final keys = counts.keys.where(byKey.containsKey).toList();
    return keys..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  take(p.mistakes.reversed, bossTypes);
  take(byCount(testMisses), bossTypes);
  take(byCount(p.mistakeMisses), bossTypes);

  for (final types in [
    bossTypes,
    {...bossTypes, ..._fallbackTypes},
  ]) {
    final pools = [
      for (final n in lessons.reversed)
        [
          for (final it in lessonItems(n))
            if (_askable(it.ex, types)) it.key,
        ]..shuffle(r),
    ];
    for (var round = 0; picked.length < bossSize; round++) {
      var any = false;
      for (final pool in pools) {
        if (round < pool.length) {
          any = true;
          take([pool[round]], types);
        }
      }
      if (!any) break;
    }
  }
  return picked.values.toList();
}
