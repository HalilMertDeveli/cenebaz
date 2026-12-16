// "Konu oturdu mu?": rule cards inside a lesson, the first-try mastery gate
// of the YDS path with "Bir tur daha", warm-up questions and unit mastery.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/course_repository.dart';
import 'package:lingora/data/mastery.dart';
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

Map<String, dynamic> _choice(int i, {String? rule}) => {
  'type': 'choice',
  'question': 'Question $i ---- here.',
  'options': ['right$i', 'wrong$i', 'other$i'],
  'answer': 0,
  'explanation': "Doğru cevap 'right$i'.",
  'rule': ?rule,
};

Course _course(String id) => Course(
  id: id,
  title: 'YDS',
  fromLang: 'tr',
  learningLang: 'en',
  sections: [
    Section.fromJson(
      {'id': 's1', 'index': 1, 'title': 'Bölüm 1'},
      units: [
        Unit.fromJson({
          'id': 'u1',
          'title': 'Zamanlar',
          'description': '',
          'color': '0xFF1E88E5',
          'nodes': [
            {
              'id': 'a',
              'type': 'lesson',
              'title': 'Kelimeler',
              'exercises': [for (var i = 0; i < 4; i++) _choice(i)],
            },
            {
              'id': 'b',
              'type': 'lesson',
              'title': 'Geniş zaman mı, şimdiki zaman mı?',
              'rules': [
                {
                  'id': 'r1',
                  'title': 'Alışkanlık: geniş zaman',
                  'body': 'Her gün yapılan iş **V1 / V-s** ile anlatılır.',
                  'examples': ['She drinks tea every morning. — Her sabah çay içer.'],
                },
                {'id': 'r2', 'title': 'Şu an: şimdiki zaman', 'body': '**am/is/are + V-ing**'},
              ],
              'exercises': [
                _choice(10, rule: 'r1'),
                _choice(11, rule: 'r1'),
                _choice(12, rule: 'r2'),
                _choice(13, rule: 'r2'),
                _choice(14, rule: 'r2'),
              ],
            },
            {'id': 't', 'type': 'test', 'title': 'Ünite testi'},
          ],
        }),
      ],
    ),
  ],
);

void main() {
  group('scores', () {
    LessonItem item(String key) => (key: key, ex: Exercise.fromJson(_choice(0)));

    test('the first-try score counts each question once, at its first answer', () {
      final items = [item('b#0'), item('b#1'), item('b#2'), item('b#3'), item('b#4')];
      expect(firstTryPercent(items, {'b#0': false, 'b#1': false, 'b#2': true, 'b#3': true, 'b#4': true}), 60);
      expect(firstTryPercent(items, {for (final it in items) it.key: true}), 100);
      expect(firstTryPercent(const [], const {}), 100);
    });

    test('warm-up questions come only from lessons already done', () {
      final course = _course('exam_yds');
      expect(warmupItems(course, 'b', (_) => false), isEmpty);
      final warm = warmupItems(course, 'b', (id) => id == 'a', Random(1));
      expect(warm, hasLength(warmupSize));
      expect(warm.every((it) => it.key.startsWith('a#')), isTrue);
      expect(warmupItems(course, 'a', (_) => true), isEmpty, reason: 'nothing before the first lesson');
    });

    test('unit mastery averages the best score of every lesson', () {
      final unit = _course('exam_yds').units.first;
      expect(unitMastery(unit, const {}), isNull);
      expect(unitMastery(unit, const {'a': 100, 'b': 60}), 80);
      expect(unitMastery(unit, const {'b': 90}), 45, reason: 'a lesson not tried counts 0');
    });

    test('a lesson inserted into a unit counts as done for a learner past it', () {
      final course = Course.fromJson({
        'id': 'exam_yds',
        'title': 'YDS',
        'fromLang': 'tr',
        'learningLang': 'en',
        'units': [
          {
            'id': 'u',
            'title': 'U',
            'color': '0xFF000000',
            'nodes': [
              {'id': 'l1', 'type': 'lesson', 'title': '1'},
              {'id': 'z1', 'type': 'lesson', 'inserted': true, 'title': 'z'},
              {'id': 'l2', 'type': 'lesson', 'title': '2'},
            ],
          },
        ],
      });
      expect(insertedLessonsBehind(course, Progress(completed: const {'l1': 1})), isEmpty);
      expect(insertedLessonsBehind(course, Progress(completed: const {'l1': 1, 'l2': 1})), ['z1']);
      expect(insertedLessonsBehind(course, Progress(completed: const {'l2': 1, 'z1': 1})), isEmpty);
    });

    test('rule cards and exercise rules are read from the course file', () {
      final b = _course('exam_yds').units.first.nodes[1];
      expect(b.rules.map((r) => r.id), ['r1', 'r2']);
      expect(b.ruleById(b.exercises.first.rule)?.title, 'Alışkanlık: geniş zaman');
      expect(b.ruleById(null), isNull);
    });
  });

  group('lesson', () {
    Future<ProviderContainer> pump(WidgetTester tester, Course course, Widget Function() home) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.binding.setSurfaceSize(const Size(420, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final container = ProviderContainer(
        overrides: [
          courseProvider.overrideWith((ref) async => course),
          courseOutlineProvider.overrideWith((ref) async => course),
          prefsProvider.overrideWithValue(prefs),
          speechProvider.overrideWithValue(FakeSpeech()),
          notificationServiceProvider.overrideWithValue(FakeNotifications()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(courseProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: buildTheme(), home: home()),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    Future<void> answer(WidgetTester tester, int option) async {
      await tester.tap(find.byKey(Key('choice-option-$option')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('check')));
      await tester.pumpAndSettle();
    }

    Future<void> next(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('feedback-continue')));
      await tester.pumpAndSettle();
    }

    Future<void> readRule(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('rule-ok')));
      await tester.pumpAndSettle();
    }

    testWidgets('rule cards come first; under the mark the lesson is not done', (tester) async {
      final course = _course('exam_yds');
      final b = course.units.first.nodes[1];
      final container = await pump(
        tester,
        course,
        () => Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => LessonScreen.forNode(b, Colors.blue))),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // The first rule card, then its questions.
      expect(find.byKey(const Key('rule-card-r1')), findsOneWidget);
      expect(find.text('Alışkanlık: geniş zaman'), findsOneWidget);
      expect(find.byKey(const Key('choice-option-0')), findsNothing);
      await readRule(tester);
      await answer(tester, 1); // wrong
      // A wrong answer offers the rule again.
      await tester.tap(find.byKey(const Key('show-rule')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rule-card-r1')), findsOneWidget);
      // Under the rule: the learner's own wrong answer and the right one.
      expect(find.byKey(const Key('rule-mistake')), findsOneWidget);
      expect(find.text('SENİN CEVABIN'), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('rule-card-r1')))).pop();
      await tester.pumpAndSettle();
      await next(tester);
      await answer(tester, 0);
      await next(tester);
      // The second rule card before its first question.
      expect(find.byKey(const Key('rule-card-r2')), findsOneWidget);
      await readRule(tester);
      await answer(tester, 1); // wrong
      await next(tester);
      await answer(tester, 0);
      await next(tester);
      await answer(tester, 0);
      await next(tester);
      // The two missed questions come back and are answered right.
      await answer(tester, 0);
      await next(tester);
      await answer(tester, 0);
      await next(tester);

      // 3 of 5 on the first try: "Bir tur daha", the lesson stays open.
      expect(find.byKey(const Key('mastery-retry')), findsOneWidget);
      expect(find.textContaining('%60'), findsOneWidget);
      expect(find.text('Alışkanlık: geniş zaman'), findsOneWidget);
      expect(find.text('Şu an: şimdiki zaman'), findsOneWidget);
      expect(container.read(progressProvider).isDone('b'), isFalse);
      expect(container.read(masteryProvider)['b'], 60);

      // Round 2: only the missed questions, each after its rule card.
      await tester.tap(find.byKey(const Key('mastery-again')));
      await tester.pumpAndSettle();
      expect(find.text('0/2'), findsOneWidget);
      await readRule(tester);
      await answer(tester, 0);
      await next(tester);
      await readRule(tester);
      await answer(tester, 0);
      await next(tester);
      expect(container.read(progressProvider).isDone('b'), isTrue);
      expect(container.read(masteryProvider)['b'], masteryPercent);
    });

    testWidgets('other courses keep the old flow: no gate', (tester) async {
      final course = _course('tr_en');
      final b = course.units.first.nodes[1];
      final container = await pump(tester, course, () => LessonScreen.forNode(b, Colors.blue));
      await readRule(tester);
      await answer(tester, 1);
      await next(tester);
      for (var i = 0; i < 4; i++) {
        if (find.byKey(const ValueKey('rule-ok')).evaluate().isNotEmpty) await readRule(tester);
        await answer(tester, 0);
        await next(tester);
      }
      await answer(tester, 0);
      await next(tester);
      expect(find.byKey(const Key('mastery-retry')), findsNothing);
      expect(find.byType(MasteryRetryScreen), findsNothing);
      expect(container.read(progressProvider).isDone('b'), isTrue);
    });
  });
}
