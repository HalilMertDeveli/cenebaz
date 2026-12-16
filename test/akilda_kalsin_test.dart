// "Aklında kalsın": a rule card's one-line memory tip, the lesson-end recap
// ("Bu derste öğrendiklerin") and missed rules in "Tekrar kartları" (due
// tomorrow, then in three days).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/course_repository.dart';
import 'package:lingora/data/progress.dart';
import 'package:lingora/data/review_grade.dart';
import 'package:lingora/models/course.dart';
import 'package:lingora/screens/lesson_result_screen.dart';
import 'package:lingora/screens/lesson_screen.dart';
import 'package:lingora/screens/study/srs_review_screen.dart';
import 'package:lingora/services/notifications.dart';
import 'package:lingora/services/speech.dart';
import 'package:lingora/study/mistake_cards.dart';
import 'package:lingora/study/review_card_data.dart';
import 'package:lingora/study/review_queue.dart';
import 'package:lingora/theme.dart';
import 'package:lingora/ui/rule_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeNotifications, FakeSpeech;

const _tip1 = 'Her gün = geniş zaman; "every" gördüysen -s takısını unutma.';

Map<String, dynamic> _choice(int i, {String? rule}) => {
  'type': 'choice',
  'question': 'Question $i ---- here.',
  'options': ['right$i', 'wrong$i', 'other$i'],
  'answer': 0,
  'explanation': "Doğru cevap 'right$i'.",
  'rule': ?rule,
};

Map<String, dynamic> _rule(String id, {String? tip}) => switch (id) {
  'r1' => {
    'id': 'r1',
    'title': 'Alışkanlık: geniş zaman',
    'body': 'Her gün yapılan iş **V1 / V-s** ile anlatılır.',
    'examples': ['She drinks tea every morning. — Her sabah çay içer.'],
    'tip': ?tip,
  },
  'r2' => {'id': 'r2', 'title': 'Şu an: şimdiki zaman', 'body': '**am/is/are + V-ing**', 'tip': ?tip},
  'r3' => {'id': 'r3', 'title': 'Durum fiilleri', 'body': 'know, like: -ing almaz.'},
  _ => {'id': id, 'title': 'Kural $id', 'body': 'Açıklama.'},
};

Course _course(String id) => Course(
  id: id,
  title: 'Genel',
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
              'id': 'b',
              'type': 'lesson',
              'title': 'Geniş zaman mı, şimdiki zaman mı?',
              'rules': [_rule('r1', tip: _tip1), _rule('r2')],
              'exercises': [
                _choice(10, rule: 'r1'),
                _choice(11, rule: 'r1'),
                _choice(12, rule: 'r2'),
                _choice(13, rule: 'r2'),
                _choice(14, rule: 'r2'),
              ],
            },
          ],
        }),
      ],
    ),
  ],
);

final _now = DateTime(2026, 11, 12, 9);
final _today = dayKey(_now);
String _inDays(int d) => dayKey(_now.add(Duration(days: d)));

RuleCard get _r1 => RuleCard.fromJson(_rule('r1', tip: _tip1));

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget Function() home, {
  Progress progress = const Progress(onboarded: true, remindersEnabled: false),
  Course? course,
}) async {
  SharedPreferences.setMockInitialValues({'progress_v1': jsonEncode(progress.toJson())});
  final prefs = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
    disableAnimations: true,
  );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final c = course ?? _course('tr_en');
  final container = ProviderContainer(
    overrides: [
      courseProvider.overrideWith((ref) async => c),
      courseOutlineProvider.overrideWith((ref) async => c),
      prefsProvider.overrideWithValue(prefs),
      clockProvider.overrideWithValue(() => _now),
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

Widget _opener(Widget Function() screen) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen())),
        child: const Text('open'),
      ),
    ),
  ),
);

void main() {
  group('tip', () {
    test('a rule card reads its tip; a blank or missing tip is none', () {
      expect(_r1.tip, _tip1);
      expect(RuleCard.fromJson(_rule('r2')).tip, isNull);
      expect(RuleCard.fromJson({..._rule('r2'), 'tip': '  '}).tip, isNull);
      final b = _course('tr_en').units.first.nodes.first;
      expect(b.ruleById('r1')?.tip, _tip1);
    });

    testWidgets('the card shows the tip under the examples, also in "Kuralı göster"', (tester) async {
      await _pump(
        tester,
        () => Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                RuleCardView(rule: _r1),
                TextButton(
                  onPressed: () => showRuleSheet(
                    context,
                    _r1,
                    mistake: const RuleMistake(picked: 'drink', answer: 'drinks'),
                  ),
                  child: const Text('sheet'),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('rule-tip')), findsOneWidget);
      expect(find.textContaining('Aklında kalsın', findRichText: true), findsOneWidget);
      expect(find.textContaining(_tip1, findRichText: true), findsOneWidget);
      expect(find.byIcon(Icons.lightbulb_rounded), findsOneWidget);
      // Under the explanation and the example.
      final tipY = tester.getTopLeft(find.byKey(const Key('rule-tip'))).dy;
      expect(tipY, greaterThan(tester.getTopLeft(find.text('She drinks tea every morning.')).dy));

      await tester.tap(find.text('sheet'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rule-tip')), findsNWidgets(2));
      // The learner's wrong answer still shows under the card.
      expect(find.byKey(const Key('rule-mistake')), findsOneWidget);
    });

    testWidgets('a card without a tip has no tip line', (tester) async {
      await _pump(tester, () => Scaffold(body: RuleCardView(rule: RuleCard.fromJson(_rule('r2')))));
      expect(find.byKey(const Key('rule-tip')), findsNothing);
    });
  });

  group('recap', () {
    test('up to three of the lesson\'s rules, missed ones first', () {
      final lesson = PathNode.fromJson({
        'id': 'x',
        'type': 'lesson',
        'title': 'X',
        'rules': [_rule('r1'), _rule('r2'), _rule('r3'), _rule('r4')],
      });
      expect(recapRules(lesson, const {}).map((r) => r.id), ['r1', 'r2', 'r3']);
      expect(recapRules(lesson, const {'r4', 'r2'}).map((r) => r.id), ['r2', 'r4', 'r1']);
      expect(recapRules(null, const {}), isEmpty);
      expect(recapRules(PathNode.fromJson({'id': 'y', 'type': 'lesson', 'title': 'Y'}), const {}), isEmpty);
    });

    testWidgets('the result screen lists the rules with their tips; a tap opens the card', (tester) async {
      await _pump(
        tester,
        () => LessonResultScreen(
          reward: const LessonReward(xp: 15, streak: 1, streakExtended: false, todayXp: 15, dailyGoal: 30),
          accuracy: 80,
          duration: const Duration(seconds: 70),
          perfect: false,
          showStreak: false,
          showQuests: false,
          rules: [_r1, RuleCard.fromJson(_rule('r2'))],
          missedRules: const {'r1'},
        ),
      );
      expect(find.text('BU DERSTE ÖĞRENDİKLERİN'), findsOneWidget);
      expect(find.text('Alışkanlık: geniş zaman'), findsOneWidget);
      expect(find.text('Şu an: şimdiki zaman'), findsOneWidget);
      expect(find.byKey(const Key('rule-tip')), findsOneWidget, reason: 'only r1 has a tip');
      expect(find.byKey(const Key('recap-missed-r1')), findsOneWidget);
      expect(find.byKey(const Key('recap-missed-r2')), findsNothing);

      await tester.tap(find.byKey(const Key('recap-rule-r2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rule-card-r2')), findsOneWidget);
    });

    testWidgets('no rules: no recap', (tester) async {
      await _pump(
        tester,
        () => const LessonResultScreen(
          reward: LessonReward(xp: 15, streak: 1, streakExtended: false, todayXp: 15, dailyGoal: 30),
          accuracy: 100,
          duration: Duration(seconds: 70),
          perfect: true,
          showStreak: false,
          showQuests: false,
        ),
      );
      expect(find.byKey(const Key('rule-recap')), findsNothing);
    });
  });

  group('review', () {
    test('a missed rule comes back tomorrow, then in three days', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs), clockProvider.overrideWithValue(() => _now)],
      );
      addTearDown(c.dispose);
      final n = c.read(progressProvider.notifier);
      final card = ruleMistakeCard(_r1, nodeId: 'b', key: 'b#0', day: _today);
      expect(card.id, ruleCardId('b', 'r1'));
      expect(isRuleCardId(card.id), isTrue);
      n.queueRuleReview(card);
      var p = c.read(progressProvider);
      expect(p.mistakeCard(card.id)?.why, _tip1);
      expect((p.wordBox[card.id], p.wordDue[card.id]), (1, _inDays(1)));

      // Not due today, due tomorrow; never a "new" card.
      final course = _course('tr_en');
      final deck = mistakeWordCards(p.mistakeCards);
      expect(reviewQueue(course, p, today: _today, cards: deck).isEmpty, isTrue);
      final tomorrow = reviewQueue(course, p, today: _inDays(1), cards: deck);
      expect(tomorrow.due.map((w) => w.id), [card.id]);
      expect(tomorrow.fresh, isEmpty);

      // Remembered: three days later.
      expect(scheduleReview(p.wordBox[card.id], ReviewGrade.good).days, 3);
      // Missed again the same day: one card, still due tomorrow.
      n.queueRuleReview(card);
      p = c.read(progressProvider);
      expect(p.mistakeCards.where((m) => m.id == card.id), hasLength(1));
      expect(p.wordDue[card.id], _inDays(1));

      // Kept like other review cards.
      final back = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.mistakeCard(card.id)?.en, 'Alışkanlık: geniş zaman');
      expect(back.wordDue[card.id], _inDays(1));
    });

    test('the review card: title in front; explanation, example and tip behind', () {
      final data = ReviewCardData.fromRule(ruleMistakeCard(_r1, nodeId: 'b', key: 'b#0', day: _today));
      expect(data.rule, isTrue);
      expect(data.en, 'Alışkanlık: geniş zaman');
      expect(data.tr, contains('V1 / V-s'));
      expect(data.exampleEn, 'She drinks tea every morning.');
      expect(data.exampleTr, 'Her sabah çay içer.');
      expect((data.noteLabel, data.note), ('Aklında kalsın', _tip1));
      final bare = ReviewCardData.fromRule(
        ruleMistakeCard(RuleCard.fromJson(_rule('r2')), nodeId: 'b', key: 'b#2', day: _today),
      );
      expect((bare.note, bare.exampleEn), (null, null));
    });

    testWidgets('"Tekrar kartları" shows a due rule card and grades it like the others', (tester) async {
      final card = ruleMistakeCard(_r1, nodeId: 'b', key: 'b#0', day: _today);
      final c = await _pump(
        tester,
        () => const SrsReviewScreen(),
        progress: Progress(
          onboarded: true,
          remindersEnabled: false,
          mistakeCards: [card],
          wordBox: {card.id: 1},
          wordDue: {card.id: _today},
        ),
      );
      expect(tester.widget<Text>(find.byKey(const Key('srs-front'))).data, 'Alışkanlık: geniş zaman');
      expect(find.text('Kuralı hatırla, sonra kartı çevir'), findsOneWidget);
      await tester.tap(find.byKey(const Key('srs-show')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('srs-back')), findsOneWidget);
      expect(find.textContaining('She drinks tea every morning.', findRichText: true), findsOneWidget);
      expect(find.textContaining(_tip1, findRichText: true), findsOneWidget);
      expect(find.textContaining('Aklında kalsın', findRichText: true), findsOneWidget);
      expect(find.text('3 gün'), findsOneWidget, reason: '"Bildim" brings it back in three days');
      await tester.tap(find.byKey(const Key('grade-good')));
      await tester.pumpAndSettle();
      final p = c.read(progressProvider);
      expect((p.wordBox[card.id], p.wordDue[card.id]), (2, _inDays(3)));
      expect(find.byKey(const Key('review-summary')), findsOneWidget);
    });
  });

  group('lesson', () {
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

    testWidgets('a wrong answer queues its rule; the result recaps the lesson\'s rules', (tester) async {
      final course = _course('tr_en');
      final b = course.units.first.nodes.first;
      final c = await _pump(
        tester,
        () => _opener(() => LessonScreen.forNode(b, Colors.blue)),
        course: course,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // The rule card before its first question shows the tip.
      expect(find.byKey(const Key('rule-card-r1')), findsOneWidget);
      expect(find.byKey(const Key('rule-tip')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('rule-ok')));
      await tester.pumpAndSettle();
      await answer(tester, 1); // wrong
      final id = ruleCardId('b', 'r1');
      var p = c.read(progressProvider);
      expect(p.mistakeCard(id)?.kind, ruleCardKind);
      expect((p.wordBox[id], p.wordDue[id]), (1, _inDays(1)));
      // "Kuralı göster" has the tip too.
      await tester.tap(find.byKey(const Key('show-rule')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rule-tip')), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('rule-card-r1')))).pop();
      await tester.pumpAndSettle();
      await next(tester);

      for (var i = 0; i < 5; i++) {
        if (find.byKey(const ValueKey('rule-ok')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const ValueKey('rule-ok')));
          await tester.pumpAndSettle();
        }
        await answer(tester, 0);
        await next(tester);
      }
      p = c.read(progressProvider);
      expect(p.isDone('b'), isTrue);
      expect(p.wordBox.containsKey(ruleCardId('b', 'r2')), isFalse, reason: 'r2 was never missed');

      expect(find.byKey(const Key('lesson-result')), findsOneWidget);
      expect(find.byKey(const Key('rule-recap')), findsOneWidget);
      expect(find.byKey(const Key('recap-missed-r1')), findsOneWidget);
      expect(find.byKey(const Key('recap-rule-r2')), findsOneWidget);
      // The combo bonus banner can push the recap below the fold.
      await tester.ensureVisible(find.byKey(const Key('recap-rule-r1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('recap-rule-r1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rule-card-r1')), findsOneWidget);
    });
  });
}
