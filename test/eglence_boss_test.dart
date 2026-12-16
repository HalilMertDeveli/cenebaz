// Eğlence: Ünite boss'u. Once every lesson of a unit is done the path offers a
// timed challenge; 4 of 5 right earns the unit badge and XP, losing costs
// nothing and offers a retry.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/practice.dart';
import 'package:lingora/data/progress.dart';
import 'package:lingora/data/unit_boss.dart';
import 'package:lingora/models/course.dart';
import 'package:lingora/screens/boss_screen.dart';
import 'package:lingora/services/notifications.dart';
import 'package:lingora/services/speech.dart';
import 'package:lingora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeNotifications, FakeSpeech, pumpApp;

Exercise _choice(int i) => Exercise(
  type: ExerciseType.choice,
  question: 'Soru $i',
  options: ['right$i', 'wrongA$i', 'wrongB$i'],
  answerIndex: 0,
);

PathNode _lesson(String id, int n, {int from = 0}) => PathNode(
  id: id,
  type: NodeType.lesson,
  title: id,
  description: '',
  exercises: [for (var i = 0; i < n; i++) _choice(from + i)],
);

Unit _unit() => Unit(
  id: 'ub',
  title: 'Boss Ünitesi',
  description: '',
  color: Colors.teal,
  nodes: [
    _lesson('ub1', 4),
    _lesson('ub2', 4, from: 10),
    const PathNode(id: 'ubt', type: NodeType.test, title: 'Test', description: ''),
  ],
);

Course _course() =>
    Course.fromJson(jsonDecode(File('assets/courses/tr_en.json').readAsStringSync()) as Map<String, dynamic>);

Future<ProviderContainer> _pumpBoss(WidgetTester tester, List<LessonItem> items, {String prefs = ''}) async {
  SharedPreferences.setMockInitialValues({if (prefs.isNotEmpty) 'progress_v1': prefs});
  final p = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(p),
      speechProvider.overrideWithValue(FakeSpeech()),
      notificationServiceProvider.overrideWithValue(FakeNotifications()),
    ],
  );
  addTearDown(container.dispose);
  late BossScreen Function() build;
  build = () =>
      BossScreen(unitId: 'ub', unitTitle: 'Boss Ünitesi', items: items, color: Colors.teal, retry: build);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(),
        builder: (c, child) =>
            MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: child!),
        home: Builder(
          builder: (c) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => build())),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('aç'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return container;
}

/// Answers question [i] ("right$i" is right) and goes on.
Future<void> _answer(WidgetTester tester, int i, {required bool right}) async {
  await tester.tap(find.text(right ? 'right$i' : 'wrongA$i'));
  await tester.pump();
  await tester.tap(find.byKey(const Key('boss-check')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.byKey(const Key('feedback-continue')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  group('rules', () {
    test('ready only when every lesson of the unit is done; beaten is saved like a step', () {
      final unit = _unit();
      expect(bossReady(unit, const Progress()), isFalse);
      expect(bossReady(unit, const Progress(completed: {'ub1': 1})), isFalse);
      const done = Progress(completed: {'ub1': 1, 'ub2': 2});
      expect(bossReady(unit, done), isTrue);
      expect(bossBeaten(unit, done), isFalse);
      expect(bossBeaten(unit, const Progress(completed: {'boss_ub': 1})), isTrue);
      expect(bossNodeId('ub'), 'boss_ub');
    });

    test('missed questions come first, then the latest lessons', () {
      final unit = _unit();
      const p = Progress(mistakes: ['ub1#0', 'other#1'], mistakeMisses: {'ub1#3': 1});
      final items = bossItems(unit, p, testMisses: const {'ub1#2': 3}, random: Random(1));
      expect(items, hasLength(bossSize));
      expect([for (final it in items.take(3)) it.key], ['ub1#0', 'ub1#2', 'ub1#3']);
      // The rest from the lessons, newest first.
      expect(items[3].key, startsWith('ub2#'));
      expect({for (final it in items) it.key}, hasLength(bossSize));
    });

    test('a course unit gets five questions it can ask against the clock', () {
      final course = _course();
      for (final unit in course.units.take(5)) {
        final items = bossItems(unit, const Progress(), random: Random(2));
        expect(items, hasLength(bossSize), reason: unit.id);
        for (final it in items) {
          expect({...bossTypes, ExerciseType.select}, contains(it.ex.type), reason: it.key);
        }
      }
    });
  });

  group('screen', () {
    testWidgets('4 of 5 right wins the badge and XP once', (tester) async {
      final items = lessonItems(_lesson('ub1', 5));
      final container = await _pumpBoss(tester, items);
      expect(find.byKey(const Key('boss-intro')), findsOneWidget);
      await tester.tap(find.byKey(const Key('boss-start')));
      await tester.pump();
      expect(find.byKey(const Key('boss-clock')), findsOneWidget);
      expect(find.text('$bossSeconds'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await _answer(tester, i, right: i != 2);
      }
      expect(find.byKey(const Key('boss-won')), findsOneWidget);
      expect(find.byKey(const Key('boss-badge')), findsOneWidget);
      final p = container.read(progressProvider);
      expect(p.isDone('boss_ub'), isTrue);
      expect(p.totalXp, bossXp);
      await tester.tap(find.byKey(const Key('boss-done')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('boss-screen')), findsNothing);
    });

    testWidgets('a rematch after a win brings no more XP', (tester) async {
      final items = lessonItems(_lesson('ub1', 5));
      final container = await _pumpBoss(
        tester,
        items,
        prefs: '{"onboarded": true, "completed": {"boss_ub": 1}}',
      );
      await tester.tap(find.byKey(const Key('boss-start')));
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await _answer(tester, i, right: true);
      }
      expect(find.byKey(const Key('boss-won')), findsOneWidget);
      expect(find.byKey(const Key('boss-xp')), findsNothing);
      expect(container.read(progressProvider).totalXp, 0);
    });

    testWidgets('losing costs nothing and offers a retry; time running out counts as a miss', (tester) async {
      final items = lessonItems(_lesson('ub1', 5));
      final container = await _pumpBoss(tester, items);
      await tester.tap(find.byKey(const Key('boss-start')));
      await tester.pump();
      // No answer: the clock runs out.
      await tester.pump(const Duration(seconds: bossSeconds + 1));
      expect(find.text('Süre doldu!'), findsOneWidget);
      expect(find.text('right0'), findsWidgets); // the right answer is shown
      await tester.tap(find.byKey(const Key('feedback-continue')));
      await tester.pump();
      await _answer(tester, 1, right: false);
      for (var i = 2; i < 5; i++) {
        await _answer(tester, i, right: true);
      }
      expect(find.byKey(const Key('boss-lost')), findsOneWidget);
      final p = container.read(progressProvider);
      expect(p.isDone('boss_ub'), isFalse);
      expect(p.totalXp, 0);
      await tester.tap(find.byKey(const Key('boss-retry')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('boss-intro')), findsOneWidget);
      // Closing from the intro goes straight back.
      await tester.tap(find.byKey(const Key('boss-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('boss-screen')), findsNothing);
    });
  });

  testWidgets('the path shows the boss under a finished unit and opens it', (tester) async {
    final course = _course();
    final u1 = course.units.first;
    final done = {for (final n in u1.nodes) n.id: 1};
    await pumpApp(tester, {
      'progress_v1': jsonEncode({'onboarded': true, 'lessonsDone': 5, 'completed': done}),
    });
    final tile = find.byKey(ValueKey('boss-${u1.id}'));
    await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
    // Out from under the sticky unit band.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text("Ünite Boss'u"), findsOneWidget);
    // The next unit is not finished: no boss there.
    expect(find.byKey(ValueKey('boss-${course.units[1].id}')), findsNothing);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('boss-intro')), findsOneWidget);
  });
}
