/// Combo XP: a run of right answers in a row earns a small bonus on top of a
/// lesson's XP (docs: "Eğlence", Çenebaz 0.1.2).
///
/// * [comboX2From] in a row: the answer counts ×2, worth [comboUnitXp] × 2.
/// * [comboX3From] in a row: ×3, worth [comboUnitXp] × 3.
/// * The bonus of one session never goes past [maxComboBonusXp], so a long
///   lesson does not outweigh the lesson itself ([baseLessonXp] 10 +
///   [perfectBonusXp] 5 in lib/screens/lesson_screen.dart).
///
/// A wrong answer only ends the run: nothing earned is taken back (no hearts,
/// no penalties).
library;

/// Answers in a row from which an answer counts ×2.
const comboX2From = 5;

/// Answers in a row from which an answer counts ×3.
const comboX3From = 10;

/// What a single bonus-carrying answer is worth before its multiplier.
const comboUnitXp = 1;

/// Most combo XP a single session can add.
const maxComboBonusXp = 12;

/// The multiplier of the answer that made a run of [combo]: 1, 2 or 3.
int comboMultiplier(int combo) => combo >= comboX3From
    ? 3
    : combo >= comboX2From
    ? 2
    : 1;

/// Bonus XP of the answer that made a run of [combo] (0 below [comboX2From]).
int comboBonusFor(int combo) {
  final m = comboMultiplier(combo);
  return m > 1 ? comboUnitXp * m : 0;
}

/// Whether the run just reached a new multiplier (the celebration moments).
bool comboLevelUp(int combo) => combo == comboX2From || combo == comboX3From;

/// The combo bonus of one session, kept under [maxComboBonusXp].
class ComboXp {
  ComboXp({this.earned = 0, this.bestMultiplier = 1});

  /// Bonus XP earned so far in the session.
  int earned;

  /// Highest multiplier reached (1 when no run got to [comboX2From]).
  int bestMultiplier;

  /// Records a right answer that made a run of [combo]; returns the XP it
  /// added (0 once the cap is reached).
  int onCorrect(int combo) {
    final m = comboMultiplier(combo);
    if (m > bestMultiplier) bestMultiplier = m;
    final add = comboBonusFor(combo).clamp(0, maxComboBonusXp - earned);
    earned += add;
    return add;
  }
}
