import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/practice.dart';
import '../data/progress.dart';
import '../data/stoic.dart';
import '../data/test_retry.dart';
import '../models/course.dart';
import '../nav/flow.dart';
import '../theme.dart';
import '../data/wallet.dart' show GoldReason;
import '../services/billing/premium.dart' show premiumProvider;
import '../services/billing/premium_perks.dart' show paywallPacerProvider;
import '../services/growth/analytics.dart' show PaywallPlacement;
import '../ui/premium_offer.dart';
import '../ui/rule_card.dart';
import '../ui/gold_coin.dart';
import '../ui/my_avatar.dart';
import '../ui/mascot.dart';
import '../ui/motion.dart';
import '../ui/stoic_card.dart';
import '../ui/test_retry_widgets.dart';
import 'invite_nudge.dart';
import 'sync_status_line.dart';

/// Accuracy from which the end screen cheers (big hop) instead of a wave.
const successAccuracy = 90;

/// Screens that follow the result in the end-of-session chain
/// (docs/arayuz-referans.md, "Oturum sonu kutlama zinciri"): the streak when
/// any of them moved, the daily goal and quests, then the streak when it grew
/// today.
List<EndStep> celebrationSteps(LessonReward reward) => [
  if (hasQuestStep(reward)) (next) => QuestProgressScreen(reward: reward, onContinue: next),
  if (reward.streakExtended) (next) => StreakCelebrationScreen(streak: reward.streak, onContinue: next),
];

/// Whether [reward] moved the daily goal or a daily quest.
bool hasQuestStep(LessonReward reward) => reward.questProgress.any((q) => q.moved);

/// Rule cards in the lesson-end recap ("Bu derste öğrendiklerin").
const recapRuleCount = 3;

/// Up to [recapRuleCount] rule cards of [lesson] for the recap: the ones
/// whose questions were missed ([missed] ids) first, then in lesson order.
List<RuleCard> recapRules(PathNode? lesson, Set<String> missed) {
  final rules = lesson?.rules ?? const <RuleCard>[];
  return [
    ...rules.where((r) => missed.contains(r.id)),
    ...rules.where((r) => !missed.contains(r.id)),
  ].take(recapRuleCount).toList();
}

/// First screen of the chain: the XP counter, accuracy and time.
class LessonResultScreen extends StatefulWidget {
  const LessonResultScreen({
    super.key,
    required this.reward,
    required this.accuracy,
    required this.duration,
    required this.perfect,
    this.bestCombo = 0,
    this.comboBonus = 0,
    this.comboMultiplier = 1,
    this.headline,
    this.onContinue,
    this.showStreak = true,
    this.showQuests = true,
    this.quote,
    this.stoicStats,
    this.rules = const [],
    this.missedRules = const {},
    this.ruleColor,
  });

  final LessonReward reward;

  /// "Bu derste öğrendiklerin": the lesson's rule cards (see [recapRules]);
  /// tapping one opens it. No section when empty.
  final List<RuleCard> rules;

  /// Ids of [rules] missed in this lesson, marked "Tekrara eklendi".
  final Set<String> missedRules;

  /// Accent of the rule sheet (the unit colour).
  final Color? ruleColor;

  /// Stoic saying under the results (Profil > Stoacı sözler); none when null.
  final StoicQuote? quote;

  /// Lessons today and right answers so far, shown with [quote].
  final StoicStats? stoicStats;
  final int accuracy;
  final Duration duration;
  final bool perfect;
  final int bestCombo;

  /// Combo XP included in the total, and the highest multiplier (x2, x3)
  /// that earned it (lib/data/combo_xp.dart).
  final int comboBonus;
  final int comboMultiplier;

  /// Overrides the default "Ders tamamlandı!" title.
  final String? headline;

  /// "Devam": the next end-of-lesson screen; closes the screen when null.
  final VoidCallback? onContinue;

  /// False when a separate streak screen follows.
  final bool showStreak;

  /// False when a separate daily quest screen follows.
  final bool showQuests;

  @override
  State<LessonResultScreen> createState() => _LessonResultScreenState();
}

class _LessonResultScreenState extends State<LessonResultScreen> {
  @override
  void initState() {
    super.initState();
    SessionFx.celebrate();
  }

  @override
  Widget build(BuildContext context) {
    final reward = widget.reward;
    final t = Theme.of(context).textTheme;
    final mm = widget.duration.inMinutes.toString();
    final ss = (widget.duration.inSeconds % 60).toString().padLeft(2, '0');
    final goalDone = reward.todayXp >= reward.dailyGoal;
    final success = widget.perfect || widget.accuracy >= successAccuracy;
    const step = Duration(milliseconds: 140);
    var delay = const Duration(milliseconds: 350);
    Duration next() => delay += step;

    return Scaffold(
      key: const Key('lesson-result'),
      body: TeaCelebration(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Spacer(),
                // Celebration: Pofuduk (both modes) puts on his sunglasses for a
                // strong lesson and dances otherwise.
                Pofuduk(mood: success ? Mood.cheer : Mood.happy, size: Brand.isKid ? 150 : 124),
                const SizedBox(height: 8),
                PopIn(
                  delay: const Duration(milliseconds: 150),
                  child: Text(
                    widget.headline ?? (widget.perfect ? 'Kusursuz ders!' : 'Ders tamamlandı!'),
                    style: t.headlineSmall?.copyWith(color: Brand.isKid ? Brand.primary : Brand.ink),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    _Tile(
                      'TOPLAM XP',
                      Icons.bolt,
                      Brand.xp,
                      next(),
                      CountUp(
                        key: const Key('xp-counter'),
                        value: reward.xp,
                        prefix: '+',
                        style: _Tile.valueStyle,
                        duration: const Duration(milliseconds: 1100),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _Tile(
                      'DOĞRULUK',
                      Icons.track_changes,
                      Brand.success,
                      next(),
                      CountUp(value: widget.accuracy, prefix: '%', style: _Tile.valueStyle),
                    ),
                    const SizedBox(width: 10),
                    _Tile(
                      'SÜRE',
                      Icons.timer_outlined,
                      Brand.info,
                      next(),
                      Text('$mm:$ss', style: _Tile.valueStyle),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Altın earned with this lesson: "+N altın" pops in and counts up.
                if (reward.goldTotal > 0) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // The learner's own avatar and frame cheer the gold in.
                      const _ResultAvatar(),
                      Flexible(
                        child: GoldGain(
                          amount: reward.goldTotal,
                          delay: next(),
                          label: goldBreakdown(reward),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (reward.freezesUsed > 0)
                  _Banner(
                    delay: next(),
                    color: Brand.info,
                    icon: Icons.ac_unit_rounded,
                    text: reward.freezesUsed == 1
                        ? 'Seri dondurma serini korudu.'
                        : '${reward.freezesUsed} seri dondurma serini korudu.',
                  ),
                if (widget.bestCombo >= 3)
                  _Banner(
                    delay: next(),
                    color: Brand.streak,
                    icon: Icons.whatshot_rounded,
                    text: 'En uzun seri: ${widget.bestCombo} doğru üst üste',
                  ),
                if (widget.comboBonus > 0)
                  KeyedSubtree(
                    key: const Key('combo-bonus'),
                    child: _Banner(
                      delay: next(),
                      color: Brand.streak,
                      icon: Icons.local_fire_department_rounded,
                      text: 'Seri bonusu: +${widget.comboBonus} XP',
                      trailing: 'x${widget.comboMultiplier}',
                    ),
                  ),
                if (widget.showStreak && reward.streakExtended)
                  _Banner(
                    delay: next(),
                    color: Brand.streak,
                    icon: Icons.local_fire_department,
                    text: reward.streak == 1
                        ? 'Seri başladı! Yarın da gel.'
                        : '${reward.streak} günlük seri!',
                  ),
                if (widget.showQuests)
                  for (final q in reward.questsCompleted)
                    _Banner(
                      delay: next(),
                      color: Brand.success,
                      icon: Icons.task_alt,
                      text: 'Görev tamamlandı: ${q.title}',
                      trailing: 'Ödül hazır',
                    ),
                const SizedBox(height: 10),
                Text(
                  goalDone
                      ? 'Günlük hedef tamam: ${reward.todayXp} / ${reward.dailyGoal} XP'
                      : 'Günlük hedef: ${reward.todayXp} / ${reward.dailyGoal} XP',
                  style: TextStyle(
                    color: goalDone ? Brand.success : Brand.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                // Where this lesson is saved: phone only, account, or waiting.
                const SyncStatusLine(center: true),
                if (widget.rules.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Flexible(
                    flex: 3,
                    child: PopIn(
                      delay: next(),
                      from: 0.9,
                      child: SingleChildScrollView(
                        child: _RuleRecap(
                          rules: widget.rules,
                          missed: widget.missedRules,
                          onTap: (r) => showRuleSheet(context, r, color: widget.ruleColor),
                        ),
                      ),
                    ),
                  ),
                ],
                // With rules, the recap takes the space: the quote card would push it
                // out of sight on a phone screen.
                if (widget.quote case final quote? when widget.rules.isEmpty) ...[
                  const SizedBox(height: 16),
                  Flexible(
                    flex: 3,
                    child: PopIn(
                      delay: next(),
                      from: 0.9,
                      child: SingleChildScrollView(
                        child: StoicResultCard(quote: quote, stats: widget.stoicStats),
                      ),
                    ),
                  ),
                ],
                // A perfect run is a good moment to bring a friend (paced, never for kids).
                if (widget.perfect && widget.quote == null) ...[
                  const SizedBox(height: 14),
                  // Scrolls instead of overflowing on short screens (with the sync line).
                  const Flexible(
                    child: SingleChildScrollView(child: InviteNudge(place: InviteNudgePlace.perfectLesson)),
                  ),
                ],
                const Spacer(),
                PressableButton(
                  label: 'DEVAM',
                  onPressed: widget.onContinue ?? () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Bu derste öğrendiklerin": the lesson's rule cards, each with its title
/// and "Aklında kalsın" tip; a tap opens the full card.
class _RuleRecap extends StatelessWidget {
  const _RuleRecap({required this.rules, required this.missed, required this.onTap});

  final List<RuleCard> rules;
  final Set<String> missed;
  final void Function(RuleCard rule) onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const Key('rule-recap'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'BU DERSTE ÖĞRENDİKLERİN',
            style: TextStyle(color: p.muted, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.1),
          ),
          for (final r in rules) ...[
            const SizedBox(height: 8),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key('recap-rule-${r.id}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => onTap(r),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_stories_rounded, size: 18, color: p.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              r.title,
                              style: TextStyle(color: p.ink, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (missed.contains(r.id))
                            Text(
                              'Tekrara eklendi',
                              key: Key('recap-missed-${r.id}'),
                              style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          Icon(Icons.chevron_right_rounded, color: p.muted),
                        ],
                      ),
                      if (r.tip case final tip?) ...[
                        const SizedBox(height: 6),
                        RuleTipLine(tip: tip, compact: true),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Second screen when the lesson started or extended a streak: the flame
/// pops in, the day count rolls over and this week's days light up.
class StreakCelebrationScreen extends StatefulWidget {
  const StreakCelebrationScreen({super.key, required this.streak, this.onContinue, this.today});
  final int streak;
  final VoidCallback? onContinue;

  /// "Today" for the week row; now by default.
  final DateTime? today;

  @override
  State<StreakCelebrationScreen> createState() => _StreakCelebrationScreenState();
}

class _StreakCelebrationScreenState extends State<StreakCelebrationScreen> {
  static const _days = ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pz'];

  @override
  void initState() {
    super.initState();
    SessionFx.celebrate();
  }

  @override
  Widget build(BuildContext context) {
    final streak = widget.streak;
    final today = widget.today ?? DateTime.now();
    final lit = min(streak, 7);
    return Scaffold(
      key: const Key('streak-celebration'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Spacer(),
              Pofuduk(mood: Mood.happy, size: Brand.isKid ? 130 : 110),
              const SizedBox(height: 8),
              PopIn(from: 0.2, child: Icon(Icons.local_fire_department, color: Brand.streak, size: 84)),
              CountUp(
                key: const Key('streak-counter'),
                from: max(0, streak - 1),
                value: streak,
                duration: const Duration(milliseconds: 700),
                style: TextStyle(color: Brand.streak, fontSize: 56, fontWeight: FontWeight.w900, height: 1),
              ),
              const SizedBox(height: 6),
              Text(
                streak == 1 ? 'Seri başladı!' : '$streak günlük seri!',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              // The last seven days; today is the right-most dot.
              TapCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 6; i >= 0; i--)
                      _DayDot(
                        label: _days[today.subtract(Duration(days: i)).weekday - 1],
                        on: i < lit,
                        today: i == 0,
                        delay: Duration(milliseconds: 300 + (6 - i) * 90),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                switch (streak) {
                  1 => 'Yarın da kısa bir ders yaparsan serin büyür.',
                  7 => 'Tam bir hafta! Alışkanlık oturmaya başladı.',
                  30 => 'Bir ay boyunca her gün. Bu gerçek bir başarı!',
                  100 => '100 gün! Çok az kişi buraya kadar geliyor.',
                  _ => 'Her gün biraz: en etkili öğrenme yolu bu.',
                },
                key: const Key('streak-message'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.muted, fontSize: 16, height: 1.4),
              ),
              if (streakOfferMilestones.contains(streak)) ...[
                const SizedBox(height: 16),
                _MilestoneOffer(streak: streak),
              ] else if (streak >= 3) ...[
                const SizedBox(height: 16),
                const InviteNudge(place: InviteNudgePlace.streak),
              ],
              const Spacer(),
              PressableButton(
                label: 'DEVAM',
                onPressed: widget.onContinue ?? () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.label, required this.on, required this.today, required this.delay});
  final String label;
  final bool on;
  final bool today;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? Brand.streak : Brand.surface,
        border: Border.all(color: today ? Brand.streak : Brand.line, width: 2),
      ),
      child: on ? Icon(Icons.check_rounded, size: 18, color: onColor(Brand.streak)) : null,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: today ? Brand.streak : Brand.muted,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 6),
        if (on) PopIn(delay: delay, child: dot) else dot,
      ],
    );
  }
}

/// Third screen: today's goal and daily quests fill from where they were
/// before the lesson to where they are now, one after another.
class QuestProgressScreen extends StatefulWidget {
  const QuestProgressScreen({super.key, required this.reward, this.onContinue});
  final LessonReward reward;
  final VoidCallback? onContinue;

  /// Time each bar takes to fill, and the gap between bars.
  static const fill = Duration(milliseconds: 700);
  static const stagger = Duration(milliseconds: 350);

  @override
  State<QuestProgressScreen> createState() => _QuestProgressScreenState();
}

class _QuestProgressScreenState extends State<QuestProgressScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.reward.questsCompleted.isNotEmpty) SessionFx.celebrate();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reward;
    final t = Theme.of(context).textTheme;
    var i = 0;
    Duration nextDelay() => QuestProgressScreen.stagger * (++i);
    final anyDone = r.questsCompleted.isNotEmpty;
    return Scaffold(
      key: const Key('quest-progress'),
      body: TeaCelebration(
        active: anyDone,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Center(child: Mascot(mood: anyDone ? Mood.cheer : Mood.happy, size: 110, react: true)),
                const SizedBox(height: 8),
                Text(
                  anyDone ? 'Görev tamamlandı!' : 'Günlük görevler',
                  textAlign: TextAlign.center,
                  style: t.headlineSmall,
                ),
                const SizedBox(height: 20),
                _QuestBar(
                  key: const Key('quest-bar-goal'),
                  icon: Icons.flag_rounded,
                  color: Brand.accent,
                  title: 'Günlük hedef',
                  before: r.todayXpBefore,
                  after: r.todayXp,
                  target: r.dailyGoal,
                  unit: ' XP',
                  delay: nextDelay(),
                ),
                for (final q in r.questProgress)
                  _QuestBar(
                    key: Key('quest-bar-${q.quest.id}'),
                    icon: q.after >= q.quest.target ? Icons.task_alt : Icons.radio_button_unchecked,
                    color: Brand.success,
                    title: q.quest.title,
                    before: q.before,
                    after: q.after,
                    target: q.quest.target,
                    delay: nextDelay(),
                    trailing: q.completedNow ? 'Ödül hazır' : null,
                  ),
                const Spacer(),
                PressableButton(
                  label: 'DEVAM',
                  onPressed: widget.onContinue ?? () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuestBar extends StatefulWidget {
  const _QuestBar({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.before,
    required this.after,
    required this.target,
    required this.delay,
    this.unit = '',
    this.trailing,
  });
  final IconData icon;
  final Color color;
  final String title;
  final int before;
  final int after;
  final int target;
  final Duration delay;
  final String unit;
  final String? trailing;

  @override
  State<_QuestBar> createState() => _QuestBarState();
}

class _QuestBarState extends State<_QuestBar> {
  late double _value = _ratio(widget.before);
  bool _started = false;

  double _ratio(int v) => widget.target <= 0 ? 1 : (v / widget.target).clamp(0.0, 1.0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _value = _ratio(widget.after);
      return;
    }
    Future.delayed(widget.delay, () {
      if (mounted) setState(() => _value = _ratio(widget.after));
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final done = widget.after >= widget.target;
    final shown = done ? widget.target : widget.after;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TapCard(
        child: Row(
          children: [
            Icon(widget.icon, color: widget.color, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(widget.title, style: Theme.of(context).textTheme.titleSmall)),
                      Text(
                        '$shown / ${widget.target}${widget.unit}',
                        style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: _value),
                    duration: reduced ? Duration.zero : QuestProgressScreen.fill,
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => GlossyProgress(value: v, height: 14, color: widget.color),
                  ),
                  if (widget.trailing != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: PopIn(
                        delay: widget.delay + QuestProgressScreen.fill,
                        child: Text(
                          widget.trailing!,
                          style: TextStyle(color: widget.color, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when a unit test ends below the pass mark.
class TestFailedScreen extends StatelessWidget {
  const TestFailedScreen({
    super.key,
    required this.accuracy,
    this.onRetry,
    this.passPercent = testPassPercent,
    this.topics = const [],
    this.rule,
    this.nextAttempt = 1,
  });
  final int accuracy;
  final VoidCallback? onRetry;

  /// Pass mark of the attempt that just ended.
  final int passPercent;

  /// "Hatalarının özeti": topics missed most (none: no summary).
  final List<MissedTopic> topics;

  /// The unit's short rule, under the topics.
  final String? rule;

  /// The attempt "Tekrar dene" starts (1-based); from [hintFromAttempt] on it
  /// comes with hints.
  final int nextAttempt;

  @override
  Widget build(BuildContext context) {
    final withHints = nextAttempt >= hintFromAttempt;
    final next = nextAttemptLine(nextAttempt);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      const Mascot(mood: Mood.sad, size: 130, react: true),
                      const SizedBox(height: 12),
                      Text('Az kaldı!', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 10),
                      Text(
                        '%$accuracy doğru yaptın. Geçmek için %$passPercent gerekiyor.\n'
                        'Sık takıldığın sorular "Hatalarını çalış" listesine eklenir.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Brand.muted, fontSize: 16, height: 1.4),
                      ),
                      if (topics.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        MissSummaryCard(topics: topics, rule: rule),
                      ],
                      if (onRetry != null && next.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          next,
                          key: const Key('next-attempt-line'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Brand.muted, fontSize: 15, height: 1.4),
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
              if (onRetry != null) ...[
                PressableButton(
                  key: const Key('test-retry'),
                  label: withHints ? 'TEKRAR DENE (İPUÇLARIYLA)' : 'TEKRAR DENE',
                  onPressed: onRetry,
                ),
                const SizedBox(height: 12),
              ],
              PressableButton(
                label: 'ŞİMDİLİK ÇIK',
                outlined: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown when a skip exam ("Atlama sınavı") runs out of hearts. Nothing on
/// the path changes; the tone stays friendly.
class SkipFailedScreen extends StatelessWidget {
  const SkipFailedScreen({
    super.key,
    required this.correct,
    required this.answered,
    required this.unit,
    this.onRetry,
  });

  final int correct;
  final int answered;

  /// A unit skip exam (else a section one).
  final bool unit;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('skip-failed'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Spacer(),
            const Mascot(mood: Mood.calm, size: 150, react: true),
            const SizedBox(height: 12),
            Text(
              'Canların bitti, hiç sorun değil',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            Text(
              '$answered sorunun $correct tanesini doğru yaptın. '
              '${unit ? 'Bu ünite' : 'Bu bölüm'} yerinde duruyor: derslerle devam edebilir '
              'ya da sınavı istediğin zaman yeniden deneyebilirsin.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Brand.muted, fontSize: 16, height: 1.4),
            ),
            const Spacer(),
            if (onRetry != null) ...[
              PressableButton(key: const Key('skip-retry'), label: 'YENİDEN DENE', onPressed: onRetry),
              const SizedBox(height: 12),
            ],
            PressableButton(
              key: const Key('skip-back'),
              label: 'YOLA DÖN',
              outlined: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.delay,
    required this.color,
    required this.icon,
    required this.text,
    this.trailing,
  });
  final Duration delay;
  final Color color;
  final IconData icon;
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: PopIn(
      delay: delay,
      from: 0.85,
      child: TapCard(
        selected: true,
        color: color,
        child: Row(
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
            if (trailing != null)
              Text(
                trailing!,
                style: TextStyle(color: color, fontWeight: FontWeight.w800),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.icon, this.color, this.delay, this.value);
  final String label;
  final IconData icon;
  final Color color;
  final Duration delay;
  final Widget value;

  static TextStyle get valueStyle => TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Brand.ink);

  @override
  Widget build(BuildContext context) => Expanded(
    child: PopIn(delay: delay, child: context.isKid ? _kid() : _adult(context)),
  );

  // Reference-style stat tile in both modes: a coloured frame with the label
  // on it and the value on a card inside.
  Widget _adult(BuildContext context) => Container(
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.md + 2)),
    padding: const EdgeInsets.fromLTRB(2, 5, 2, 2),
    child: Column(
      children: [
        Text(
          sentenceCase(label),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: onColor(color), fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: Brand.card, borderRadius: BorderRadius.circular(Radii.md)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 4),
              value,
            ],
          ),
        ),
      ],
    ),
  );

  Widget _kid() => Container(
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
    padding: const EdgeInsets.fromLTRB(2, 6, 2, 2),
    child: Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 11,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: Brand.card, borderRadius: BorderRadius.circular(13)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 4),
              value,
            ],
          ),
        ),
      ],
    ),
  );
}

/// "Ders 5 · Hatasız 3 · Günlük hedef 10" under the gold gain.
String goldBreakdown(LessonReward r) => [
  for (final (reason, amount) in r.gold)
    '${switch (reason) {
      GoldReason.lesson => 'Ders',
      GoldReason.perfect => 'Hatasız',
      GoldReason.dailyGoal => 'Günlük hedef',
      GoldReason.streak => 'Seri ödülü',
      GoldReason.quest => 'Görev',
      GoldReason.league => 'Lig',
      GoldReason.rewardedAd => 'Bonus',
      GoldReason.other => 'Ödül',
      GoldReason.premium => 'Premium ×2',
    }} $amount',
].join(' · ');

/// The learner's avatar and frame next to the gold. Nothing outside a
/// ProviderScope (widget tests that build the screen alone).
/// Streak lengths whose celebration carries a soft Premium offer.
const streakOfferMilestones = {7, 30, 100};

/// Under a 7 / 30 / 100-day streak: a gentle Premium card (the streak
/// freezes keep such a streak safe). Not for Premium, Çocuk modu, or a few
/// days after the paywall was closed; nothing outside a ProviderScope.
class _MilestoneOffer extends StatelessWidget {
  const _MilestoneOffer({required this.streak});
  final int streak;

  @override
  Widget build(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
    } on StateError {
      return const SizedBox.shrink();
    }
    return Consumer(
      builder: (context, ref, _) {
        ref.watch(premiumProvider);
        if (!ref.read(paywallPacerProvider).canOffer) return const SizedBox.shrink();
        return PremiumOfferCard(
          placement: PaywallPlacement.streakMilestone,
          icon: Icons.ac_unit_rounded,
          title: '$streak günlük serini Premium ile koru',
          body: 'Her ay 2 seri dondurma, 2 kat altın ve her yanlışın açıklaması.',
        );
      },
    );
  }
}

class _ResultAvatar extends StatelessWidget {
  const _ResultAvatar();

  @override
  Widget build(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
    } on StateError {
      return const SizedBox.shrink();
    }
    return const Padding(
      padding: EdgeInsets.only(right: 10),
      child: MyAvatar(key: ValueKey('result-avatar'), size: 48),
    );
  }
}

/// After a lesson on a mastery path (lib/data/mastery.dart) whose first-try
/// score stayed under the mark: the lesson is not done yet. "Bir tur daha"
/// asks the missed questions again with their rule cards.
class MasteryRetryScreen extends StatelessWidget {
  const MasteryRetryScreen({
    super.key,
    required this.percent,
    required this.passPercent,
    required this.missed,
    required this.onRetry,
    this.rules = const [],
  });

  /// First-try score of the round that just ended.
  final int percent;
  final int passPercent;

  /// Questions missed on the first try (the next round's questions).
  final int missed;

  /// Titles of the rules behind the missed questions.
  final List<String> rules;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('mastery-retry'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    const Mascot(mood: Mood.think, size: 130, react: true),
                    const SizedBox(height: 12),
                    Text('Konu henüz oturmadı', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 10),
                    Text(
                      'İlk denemede %$percent doğru yaptın. Dersin bitmesi için %$passPercent gerekiyor.\n'
                      'Yanlış yaptığın $missed soruyu kurallarıyla bir tur daha çalışalım; kısa sürer.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Brand.muted, fontSize: 16, height: 1.4),
                    ),
                    if (rules.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        key: const Key('mastery-rules'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: context.palette.card,
                          borderRadius: BorderRadius.circular(Radii.md),
                          border: Border.all(color: context.palette.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TEKRAR EDECEĞİN KURALLAR',
                              style: TextStyle(
                                color: Brand.muted,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final r in rules)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.auto_stories_rounded,
                                      size: 18,
                                      color: context.palette.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(r, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            PressableButton(key: const Key('mastery-again'), label: 'BİR TUR DAHA', onPressed: onRetry),
            const SizedBox(height: 12),
            PressableButton(
              label: 'SONRA DEVAM EDERİM',
              outlined: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}
