import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/legacy_emoji.dart';

/// "Tuzağı yakala": an English sentence with exactly one wrong word, the kind
/// Turkish speakers and exam traps lead to; tap the wrong word, see the fix
/// and a one-line Turkish reason (assets/practice/tuzak.json, original).

const tuzakAsset = 'assets/practice/tuzak.json';

/// Length of a round.
const tuzakSeconds = 60;

/// Levels in the order they get harder.
const tuzakLevels = ['A1', 'A2', 'B1', 'B2', 'C1'];

/// Levels shown in Çocuk modu.
const tuzakKidLevels = {'A1', 'A2'};

/// XP for a round: one per two traps caught, at most [maxTuzakXp].
const maxTuzakXp = 15;
int tuzakXp(int score) => min(maxTuzakXp, score ~/ 2);

/// The progress key a round is saved under (daily quests, lessons today).
const tuzakNodeId = 'tuzak';

/// Best score, kept on the device.
const tuzakBestKey = 'tuzak_best_v1';

class TuzakItem {
  const TuzakItem({
    required this.id,
    required this.level,
    required this.sentence,
    required this.wrongIndex,
    required this.correct,
    required this.why,
  });

  factory TuzakItem.fromJson(Map<String, dynamic> j) => TuzakItem(
    id: j['id'] as String,
    level: j['level'] as String,
    sentence: j['sentence'] as String,
    wrongIndex: j['wrongIndex'] as int,
    correct: j['correct'] as String,
    why: j['why'] as String,
  );

  final String id;
  final String level;
  final String sentence;

  /// Index of the wrong word in [words].
  final int wrongIndex;

  /// The word that belongs there.
  final String correct;

  /// One short Turkish line: why.
  final String why;

  /// The sentence split on whitespace, as it is shown (one tap target each).
  List<String> get words => sentence.trim().split(RegExp(r'\s+'));

  /// The wrong word as written, without the punctuation around it.
  String get wrongWord => bareWord(words[wrongIndex]);

  /// The sentence with the wrong word fixed (punctuation kept).
  String get fixed {
    final w = [...words];
    w[wrongIndex] = w[wrongIndex].replaceFirst(bareWord(w[wrongIndex]), correct);
    return w.join(' ');
  }
}

final _edges = RegExp(r"^[^\w']+|[^\w']+$");

/// [token] without leading and trailing punctuation ("good." → "good").
String bareWord(String token) => token.replaceAll(_edges, '');

List<TuzakItem> parseTuzak(String raw) {
  final j = jsonDecode(raw) as Map<String, dynamic>;
  return [for (final it in j['items'] as List<dynamic>) TuzakItem.fromJson(it as Map<String, dynamic>)];
}

final tuzakItemsProvider = FutureProvider<List<TuzakItem>>(
  (ref) async => parseTuzak(await appBundle.loadString(tuzakAsset)),
);

/// A round's order: shuffled, easier levels a little earlier (a warm start,
/// then mixed), only [tuzakKidLevels] for kids.
List<TuzakItem> tuzakDeck(List<TuzakItem> all, {bool kid = false, Random? random}) {
  final r = random ?? Random();
  final pool = [
    for (final it in all)
      if (!kid || tuzakKidLevels.contains(it.level)) it,
  ];
  // Each item's level plus a random jitter of up to two levels.
  final rank = {for (final it in pool) it.id: tuzakLevels.indexOf(it.level) + r.nextDouble() * 2.5};
  return pool..sort((a, b) => rank[a.id]!.compareTo(rank[b.id]!));
}

int tuzakBest(SharedPreferences prefs) => prefs.getInt(tuzakBestKey) ?? 0;

/// Saves [score] when it beats the best; returns whether it did.
bool recordTuzakScore(SharedPreferences prefs, int score) {
  if (score <= tuzakBest(prefs)) return false;
  prefs.setInt(tuzakBestKey, score);
  return true;
}
