// Eğlence: combo XP (x2 from 5 right answers in a row, x3 from 10), the
// flame badge in the lesson header and the bonus on the result screen.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/combo_xp.dart';
import 'package:lingora/data/practice.dart';
import 'package:lingora/data/progress.dart';
import 'package:lingora/models/course.dart';
import 'package:lingora/screens/lesson_result_screen.dart';
import 'package:lingora/screens/lesson_screen.dart';
import 'package:lingora/services/notifications.dart';
import 'package:lingora/services/speech.dart';
import 'package:lingora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeNotifications, FakeSpeech;

/// [n] choice questions; the right option of question i is "right$i".
List<LessonItem> _items(int n) => [
  for (var i = 0; i < n; i++)
    (
      key: 'combo_test#$i',
      ex: Exercise(
        type: ExerciseType.choice,
        question: 'Soru $i',
        options: ['right$i', 'wrongA$i', 'wrongB$i', 'wrongC$i'],
        answerIndex: 0,
      ),
    ),
];

Future<ProviderContainer> _pump(WidgetTester tester, List<LessonItem> items) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      speechProvider.overrideWithValue(FakeSpeech()),
      notificationServiceProvider.overrideWithValue(FakeNotifications()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(),
        builder: (c, child) =>
            MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: child!),
        home: LessonScreen(nodeId: 'combo_test', title: 'Seri', items: items, color: Colors.indigo),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _answer(WidgetTester tester, int i, {required bool right}) async {
  await tester.tap(find.text(right ? 'right$i' : 'wrongA$i'));
  await tester.pump();
  await tester.tap(find.byKey(const Key('check-bar')));
  await tester.pumpAndSettle();
}

Future<void> _continue(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('feedback-continue')));
  await tester.pumpAndSettle();
}

void main() {
  group('combo XP rules', () {
    test('x2 from 5 in a row, x3 from 10', () {
      expect([for (var c = 1; c <= 11; c++) comboMultiplier(c)], [1, 1, 1, 1, 2, 2, 2, 2, 2, 3, 3]);
      expect(comboBonusFor(4), 0);
      expect(comboBonusFor(5), 2 * comboUnitXp);
      expect(comboBonusFor(10), 3 * comboUnitXp);
      expect(comboLevelUp(5), isTrue);
      expect(comboLevelUp(10), isTrue);
      expect(comboLevelUp(6), isFalse);
    });

    test('the bonus is capped and modest next to a lesson', () {
      final tally = ComboXp();
      for (var c = 1; c <= 30; c++) {
        tally.onCorrect(c);
      }
      expect(tally.earned, maxComboBonusXp);
      expect(tally.bestMultiplier, 3);
      // Never more than a lesson plus its perfect bonus.
      expect(maxComboBonusXp, lessThanOrEqualTo(baseLessonXp + perfectBonusXp));
    });

    test('a broken run keeps what it earned', () {
      final tally = ComboXp();
      for (var c = 1; c <= 6; c++) {
        tally.onCorrect(c);
      }
      expect(tally.earned, 4); // answers 5 and 6, x2 each
      tally.onCorrect(1);
      expect(tally.earned, 4);
      expect(tally.bestMultiplier, 2);
    });
  });

  group('in a lesson', () {
    testWidgets('the flame shows from 5 in a row and the bonus is saved with the lesson', (tester) async {
      final container = await _pump(tester, _items(6));
      for (var i = 0; i < 4; i++) {
        await _answer(tester, i, right: true);
        expect(find.byKey(const Key('combo-badge')), findsNothing);
        await _continue(tester);
      }
      await _answer(tester, 4, right: true);
      expect(find.byKey(const Key('combo-badge')), findsOneWidget);
      expect(find.text('x2'), findsOneWidget);
      // Reduced motion: no celebration overlay.
      expect(find.byKey(const Key('combo-celebration')), findsNothing);
      await _continue(tester);
      await _answer(tester, 5, right: true);
      await _continue(tester);

      expect(find.byKey(const Key('lesson-result')), findsOneWidget);
      expect(find.byKey(const Key('combo-bonus')), findsOneWidget);
      expect(find.text('Seri bonusu: +4 XP'), findsOneWidget);
      final xp = baseLessonXp + perfectBonusXp + 4;
      expect(container.read(progressProvider).totalXp, xp);
      expect(container.read(progressProvider).isDone('combo_test'), isTrue);
    });

    testWidgets('a wrong answer ends the run and hides the flame', (tester) async {
      await _pump(tester, _items(7));
      for (var i = 0; i < 5; i++) {
        await _answer(tester, i, right: true);
        await _continue(tester);
      }
      expect(find.byKey(const Key('combo-badge')), findsOneWidget);
      await _answer(tester, 5, right: false);
      expect(find.byKey(const Key('combo-badge')), findsNothing);
    });

    testWidgets('a milestone pops a short celebration when motion is on', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(420, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            speechProvider.overrideWithValue(FakeSpeech()),
            notificationServiceProvider.overrideWithValue(FakeNotifications()),
          ],
          child: MaterialApp(
            theme: buildTheme(),
            home: LessonScreen(nodeId: 'combo_test', title: 'Seri', items: _items(6), color: Colors.indigo),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        await _answer(tester, i, right: true);
        await _continue(tester);
      }
      await tester.tap(find.text('right4'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('check-bar')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('combo-celebration')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('combo-celebration')), findsNothing);
    });
  });

  testWidgets('the result screen leaves the bonus out when there is none', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          theme: buildTheme(),
          builder: (c, child) =>
              MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: child!),
          home: const LessonResultScreen(
            reward: LessonReward(xp: 10, streak: 1, streakExtended: false, todayXp: 10, dailyGoal: 20),
            accuracy: 100,
            duration: Duration(minutes: 1),
            perfect: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const Key('lesson-result')), findsOneWidget);
    expect(find.byKey(const Key('combo-bonus')), findsNothing);
  });
}
