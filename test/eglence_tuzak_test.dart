// Eğlence: "Tuzağı yakala". The content (one wrong word per sentence, a short
// Turkish reason, A1–C1) and the 60-second game with its best score and XP.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/data/progress.dart';
import 'package:lingora/data/tuzak.dart';
import 'package:lingora/screens/tuzak_screen.dart';
import 'package:lingora/services/notifications.dart';
import 'package:lingora/services/speech.dart';
import 'package:lingora/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeNotifications, FakeSpeech, pumpApp;

// Checkouts may turn LF into CRLF.
final _raw = File(tuzakAsset).readAsStringSync().replaceAll('\r\n', '\n');
final _items = parseTuzak(_raw);

const _sample = [
  TuzakItem(
    id: 'a',
    level: 'A1',
    sentence: 'She go to school.',
    wrongIndex: 1,
    correct: 'goes',
    why: 'Neden 1',
  ),
  TuzakItem(
    id: 'b',
    level: 'A1',
    sentence: 'He speak English well.',
    wrongIndex: 1,
    correct: 'speaks',
    why: 'Neden 2',
  ),
  TuzakItem(id: 'c', level: 'A1', sentence: 'They is happy.', wrongIndex: 1, correct: 'are', why: 'Neden 3'),
];

Future<ProviderContainer> _pumpGame(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(p),
      speechProvider.overrideWithValue(FakeSpeech()),
      notificationServiceProvider.overrideWithValue(FakeNotifications()),
      tuzakItemsProvider.overrideWith((ref) async => _sample),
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
        home: TuzakScreen(random: Random(3)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return container;
}

/// The sample item on screen now.
TuzakItem _shown(WidgetTester tester) =>
    _sample.firstWhere((it) => find.text(it.words.first).evaluate().isNotEmpty);

void main() {
  group('content', () {
    test('about 120 original items, every level A1–C1', () {
      expect(_items.length, inInclusiveRange(110, 140));
      final levels = {for (final it in _items) it.level};
      expect(levels, tuzakLevels.toSet());
      for (final l in tuzakLevels) {
        expect(_items.where((it) => it.level == l).length, greaterThanOrEqualTo(12), reason: l);
      }
      expect({for (final it in _items) it.id}, hasLength(_items.length));
      expect({for (final it in _items) it.sentence}, hasLength(_items.length));
    });

    test('each item has exactly one wrong word, a real fix and a short Turkish reason', () {
      for (final it in _items) {
        final words = it.words;
        expect(it.wrongIndex, inInclusiveRange(0, words.length - 1), reason: it.id);
        expect(it.wrongWord, isNotEmpty, reason: it.id);
        expect(it.correct.trim(), it.correct, reason: it.id);
        expect(it.correct, isNot(contains(' ')), reason: it.id);
        expect(it.wrongWord.toLowerCase(), isNot(it.correct.toLowerCase()), reason: it.id);
        expect(it.fixed, isNot(it.sentence), reason: it.id);
        // Only the trap changes.
        final fixed = it.fixed.split(' ');
        for (var i = 0; i < words.length; i++) {
          if (i != it.wrongIndex) expect(fixed[i], words[i], reason: it.id);
        }
        expect(it.why.length, inInclusiveRange(15, 120), reason: it.id);
        expect(it.why, isNot(contains('**')), reason: it.id);
        expect(it.sentence, matches(RegExp(r'[.?!]$')), reason: it.id);
      }
    });

    test('the reasons are in Turkish', () {
      final turkish = _items.where((it) => RegExp('[çğıöşüÇĞİÖŞÜ]').hasMatch(it.why)).length;
      expect(turkish, greaterThan(_items.length * 0.8));
    });

    test('the file keeps its own format', () {
      expect(_raw.endsWith('\n'), isTrue);
      expect(const JsonEncoder.withIndent('  ').convert(jsonDecode(_raw)), _raw.trimRight());
    });

    test('the fix keeps punctuation around the word', () {
      const it = TuzakItem(
        id: 'x',
        level: 'A2',
        sentence: 'She speaks English very good.',
        wrongIndex: 4,
        correct: 'well',
        why: 'Zarf gerekir.',
      );
      expect(it.wrongWord, 'good');
      expect(it.fixed, 'She speaks English very well.');
    });

    test('a round starts easier; kids get A1–A2 only', () {
      final deck = tuzakDeck(_items, random: Random(5));
      expect(deck, hasLength(_items.length));
      int rank(TuzakItem it) => tuzakLevels.indexOf(it.level);
      final head = deck.take(10).map(rank).reduce((a, b) => a + b) / 10;
      final tail = deck.skip(deck.length - 10).map(rank).reduce((a, b) => a + b) / 10;
      expect(head, lessThan(tail));
      final kid = tuzakDeck(_items, kid: true, random: Random(5));
      expect(kid, isNotEmpty);
      expect(kid.every((it) => tuzakKidLevels.contains(it.level)), isTrue);
    });

    test('XP is small and capped; the best score only goes up', () async {
      expect(tuzakXp(0), 0);
      expect(tuzakXp(7), 3);
      expect(tuzakXp(100), maxTuzakXp);
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance();
      expect(recordTuzakScore(p, 5), isTrue);
      expect(recordTuzakScore(p, 3), isFalse);
      expect(tuzakBest(p), 5);
    });
  });

  group('game', () {
    testWidgets('a catch scores and explains; a miss shows the right word', (tester) async {
      await _pumpGame(tester);
      expect(find.byKey(const Key('tuzak-intro')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tuzak-start')));
      await tester.pump();
      expect(find.byKey(const Key('tuzak-clock')), findsOneWidget);
      expect(find.text('$tuzakSeconds'), findsOneWidget);

      var it = _shown(tester);
      await tester.tap(find.byKey(Key('tuzak-word-${it.wrongIndex}')));
      await tester.pump();
      expect(find.text('Yakaladın!'), findsOneWidget);
      expect(find.text(it.why), findsOneWidget);
      expect(find.text(it.fixed), findsOneWidget);
      expect(find.text('✓ 1'), findsOneWidget);
      // The clock waits while the reason is read.
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('$tuzakSeconds'), findsOneWidget);
      // Then the next sentence comes by itself.
      await tester.pump(TuzakScreen.caughtPause);
      expect(find.byKey(const Key('tuzak-feedback')), findsNothing);

      it = _shown(tester);
      await tester.tap(find.byKey(const Key('tuzak-word-0')));
      await tester.pump();
      expect(find.text('Tuzak buradaydı: ${it.wrongWord} → ${it.correct}'), findsOneWidget);
      expect(find.text('✓ 1'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tuzak-next')));
      await tester.pump();
      expect(find.byKey(const Key('tuzak-feedback')), findsNothing);
    });

    testWidgets('the round ends after 60 s with the score, best score and a little XP', (tester) async {
      final container = await _pumpGame(tester, prefs: {tuzakBestKey: 1});
      expect(find.byKey(const Key('tuzak-intro-best')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tuzak-start')));
      await tester.pump();
      for (var n = 0; n < 4; n++) {
        final it = _shown(tester);
        await tester.tap(find.byKey(Key('tuzak-word-${it.wrongIndex}')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('tuzak-next')));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: tuzakSeconds + 1));
      expect(find.byKey(const Key('tuzak-end')), findsOneWidget);
      expect(find.text('Yeni rekor!'), findsOneWidget);
      expect(find.text('En iyi skorun: 4'), findsOneWidget);
      expect(find.text('+${tuzakXp(4)} XP'), findsOneWidget);
      final p = container.read(progressProvider);
      expect(p.totalXp, tuzakXp(4));
      expect(p.isDone(tuzakNodeId), isTrue);
      expect(container.read(prefsProvider).getInt(tuzakBestKey), 4);

      // Again: a fresh round.
      await tester.tap(find.byKey(const Key('tuzak-again')));
      await tester.pump();
      expect(find.text('✓ 0'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tuzak-close')));
      await tester.pump();
    });
  });

  testWidgets('the Pratik tab opens the game', (tester) async {
    await pumpApp(tester, {'progress_v1': '{"onboarded": true}'});
    await tester.tap(find.text('Pratik').last);
    await tester.pumpAndSettle();
    final tile = find.byKey(const Key('hub-tuzak'));
    await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    expect(find.text('Tuzağı yakala'), findsOneWidget);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tuzak-intro')), findsOneWidget);
  });
}
