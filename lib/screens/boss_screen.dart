import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/practice.dart';
import '../data/progress.dart';
import '../data/test_retry.dart';
import '../data/unit_boss.dart';
import '../exercises/choice_exercise.dart';
import '../exercises/common.dart';
import '../exercises/fill_blank_exercise.dart';
import '../exercises/select_exercise.dart';
import '../models/course.dart';
import '../nav/flow.dart';
import '../theme.dart';
import '../ui/mascot.dart';
import '../ui/motion.dart';
import '../ui/session.dart';

/// The boss screen of [unit] (its lessons' exercises loaded), or null when
/// the unit has no question a boss can ask. "Tekrar dene" builds a new one.
BossScreen? bossScreenFor(Unit unit, Progress p, TestRetryStore tests, {required Color color}) {
  BossScreen? build() {
    final misses = <String, int>{};
    for (final n in unit.nodes.where((n) => n.type == NodeType.test)) {
      for (final e in tests.load(n.id).missed.entries) {
        misses[e.key] = (misses[e.key] ?? 0) + e.value;
      }
    }
    final items = bossItems(unit, p, testMisses: misses);
    if (items.isEmpty) return null;
    return BossScreen(
      unitId: unit.id,
      unitTitle: unit.title,
      items: items,
      color: color,
      retry: () => build()!,
    );
  }

  return build();
}

/// Ünite boss'u (lib/data/unit_boss.dart): a few hard questions of a unit,
/// each against a clock. [bossPassCorrect] right answers earn the unit badge
/// and [bossXp]; anything less costs nothing and offers "Tekrar dene".
class BossScreen extends ConsumerStatefulWidget {
  const BossScreen({
    super.key,
    required this.unitId,
    required this.unitTitle,
    required this.items,
    required this.color,
    this.retry,
  });

  final String unitId;
  final String unitTitle;
  final List<LessonItem> items;
  final Color color;

  /// A fresh attempt ("Tekrar dene"); the button is hidden when null.
  final BossScreen Function()? retry;

  @override
  ConsumerState<BossScreen> createState() => _BossScreenState();
}

enum _Phase { intro, question, result }

class _BossScreenState extends ConsumerState<BossScreen> {
  _Phase _phase = _Phase.intro;
  int _pos = 0;
  int _correct = 0;
  Grader? _grader;

  /// null while answering; true/false after checking or when time ran out.
  bool? _lastCorrect;
  bool _timedOut = false;
  int _shake = 0;

  Timer? _timer;

  /// Tenths of a second left on the current question.
  int _left = 0;

  /// Set when the boss was won: the XP it brought (0 on a rematch).
  int? _wonXp;
  bool _firstWin = false;

  /// Already beaten before this round: a rematch gives no XP.
  late final bool _beaten = ref.read(progressProvider).isDone(bossNodeId(widget.unitId));
  static const _prize = '$bossPassCorrect doğru yaparsan ünite rozeti ve +$bossXp XP senin. ';

  late final int _seconds = context.isKid ? bossSecondsKid : bossSeconds;

  LessonItem get _current => widget.items[_pos];
  bool get _won => _correct >= bossPassCorrect.clamp(1, widget.items.length);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() => _phase = _Phase.question);
    _startClock();
  }

  void _startClock() {
    _timer?.cancel();
    _left = _seconds * 10;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || _lastCorrect != null) return;
      setState(() => _left--);
      if (_left <= 0) _answer(timeout: true);
    });
  }

  void _answer({bool timeout = false}) {
    _timer?.cancel();
    final right = !timeout && (_grader?.call() ?? false);
    setState(() {
      _timedOut = timeout;
      _lastCorrect = right;
      if (right) {
        _correct++;
      } else {
        _shake++;
      }
    });
    if (right) {
      SessionFx.correct();
    } else {
      SessionFx.wrong();
      // A miss here is a miss like any other: it can come back in review.
      ref.read(progressProvider.notifier).recordWrong(_current.key);
    }
  }

  void _next() {
    if (_pos + 1 >= widget.items.length) {
      _finish();
      return;
    }
    setState(() {
      _pos++;
      _grader = null;
      _lastCorrect = null;
      _timedOut = false;
    });
    _startClock();
  }

  void _finish() {
    _timer?.cancel();
    var xp = 0;
    if (_won) {
      final p = ref.read(progressProvider);
      _firstWin = !p.isDone(bossNodeId(widget.unitId));
      if (_firstWin) {
        final reward = ref
            .read(progressProvider.notifier)
            .completeNode(
              bossNodeId(widget.unitId),
              xp: bossXp,
              correct: _correct,
              answered: widget.items.length,
              perfect: _correct == widget.items.length,
            );
        xp = reward.xp;
      }
      SessionFx.celebrate();
    }
    setState(() {
      _wonXp = _won ? xp : null;
      _phase = _Phase.result;
    });
  }

  Future<void> _confirmQuit() async {
    if (_phase != _Phase.question) {
      Navigator.of(context).pop();
      return;
    }
    final quit = await confirmQuitFlow(
      context,
      title: 'Boss savaşından çıkılsın mı?',
      detail: 'Hiçbir şey kaybetmezsin; istediğin zaman yeniden deneyebilirsin.',
    );
    if (quit && mounted) {
      _timer?.cancel();
      Navigator.of(context).pop();
    }
  }

  Widget _exercise() {
    final ex = _current.ex;
    final locked = _lastCorrect != null;
    void onReady(Grader? g) => setState(() => _grader = g);
    final key = ValueKey('boss-$_pos');
    return switch (ex.type) {
      ExerciseType.fillBlank => FillBlankExercise(key: key, ex: ex, locked: locked, onReady: onReady),
      ExerciseType.select => SelectExercise(key: key, ex: ex, locked: locked, onReady: onReady),
      _ => ChoiceExercise(key: key, ex: ex, locked: locked, onReady: onReady),
    };
  }

  Widget _clock() {
    final secs = (_left / 10).ceil();
    final low = secs <= 5;
    final color = low ? Brand.error : Brand.accent;
    return Row(
      children: [
        Expanded(
          child: GlossyProgress(value: _left / (_seconds * 10), color: color),
        ),
        const SizedBox(width: 10),
        Icon(Icons.timer_rounded, color: color, size: 20),
        const SizedBox(width: 4),
        SizedBox(
          width: 26,
          child: Text(
            '$secs',
            key: const Key('boss-clock'),
            style: TextStyle(fontWeight: FontWeight.w900, color: low ? Brand.error : Brand.ink),
          ),
        ),
      ],
    );
  }

  Widget _top() => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
    child: Row(
      children: [
        IconButton(
          key: const Key('boss-close'),
          tooltip: 'Kapat',
          icon: Icon(Icons.close, color: Brand.muted),
          onPressed: _confirmQuit,
        ),
        Icon(Icons.shield_rounded, color: widget.color, size: 22),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            "ÜNİTE BOSS'U",
            style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w900, letterSpacing: 1, fontSize: 13),
          ),
        ),
        if (_phase == _Phase.question)
          Text(
            '${_pos + 1}/${widget.items.length}',
            key: const Key('boss-count'),
            style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w800, fontSize: 15),
          ),
      ],
    ),
  );

  Widget _intro() => Column(
    key: const Key('boss-intro'),
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Center(child: Mascot(mood: Mood.think, size: 120, decorative: true)),
      const SizedBox(height: 16),
      Text(
        "“${widget.unitTitle}” ünitesinin\nboss'u seni bekliyor!",
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 10),
      Text(
        '${widget.items.length} zor soru, her biri $_seconds saniye. '
        '${_beaten ? 'Rozet zaten senin; bu rövanş XP vermez. ' : _prize}'
        'Kaybedersen hiçbir şey eksilmez.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Brand.muted, fontSize: 15, height: 1.4),
      ),
      const SizedBox(height: 24),
      PressableButton(key: const Key('boss-start'), label: 'BAŞLA', color: widget.color, onPressed: _start),
    ],
  );

  Widget _result() {
    final won = _wonXp != null;
    final total = widget.items.length;
    final body = Column(
      key: Key(won ? 'boss-won' : 'boss-lost'),
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (won)
          PopIn(
            from: 0.3,
            child: Center(
              child: Container(
                key: const Key('boss-badge'),
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Brand.accent.withValues(alpha: 0.18),
                  border: Border.all(color: Brand.accent, width: 4),
                ),
                child: Icon(Icons.military_tech_rounded, color: Brand.accent, size: 72),
              ),
            ),
          )
        else
          const Center(child: Mascot(mood: Mood.calm, size: 120, decorative: true)),
        const SizedBox(height: 16),
        Text(
          won ? "Boss'u yendin!" : 'Bu sefer olmadı',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          won
              ? (_firstWin
                    ? '$total soruda $_correct doğru. “${widget.unitTitle}” rozeti artık senin.'
                    : '$total soruda $_correct doğru. Bu rozet zaten sendeydi, formunu korudun.')
              : '$total soruda $_correct doğru; $bossPassCorrect doğru gerekiyordu. '
                    'Hiçbir şey kaybetmedin, bir daha dene!',
          textAlign: TextAlign.center,
          style: TextStyle(color: Brand.muted, fontSize: 15, height: 1.4),
        ),
        if (won && _wonXp! > 0) ...[
          const SizedBox(height: 16),
          Center(
            child: CountUp(
              key: const Key('boss-xp'),
              value: _wonXp!,
              prefix: '+',
              suffix: ' XP',
              style: TextStyle(color: Brand.xp, fontWeight: FontWeight.w900, fontSize: 28),
            ),
          ),
        ],
        const SizedBox(height: 28),
        if (!won && widget.retry != null) ...[
          PressableButton(
            key: const Key('boss-retry'),
            label: 'TEKRAR DENE',
            color: widget.color,
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => widget.retry!()),
            ),
          ),
          const SizedBox(height: 12),
        ],
        PressableButton(
          key: const Key('boss-done'),
          label: won ? 'DEVAM' : 'YOLA DÖN',
          outlined: !won,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
    return won ? TeaCelebration(child: body) : body;
  }

  @override
  Widget build(BuildContext context) {
    final question = _phase == _Phase.question;
    return PopScope(
      canPop: !question,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        key: const Key('boss-screen'),
        body: SafeArea(
          child: Column(
            children: [
              _top(),
              if (question) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: _clock()),
              Expanded(
                child: switch (_phase) {
                  _Phase.intro => Padding(padding: const EdgeInsets.all(24), child: _intro()),
                  _Phase.result => Padding(padding: const EdgeInsets.all(24), child: _result()),
                  _Phase.question => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Shake(trigger: _shake, child: _exercise()),
                  ),
                },
              ),
              if (question)
                _lastCorrect == null
                    ? CheckBar(key: const ValueKey('boss-check'), onCheck: _grader != null ? _answer : null)
                    : AnswerFeedbackPanel(
                        key: ValueKey('boss-fb-$_pos'),
                        correct: _lastCorrect!,
                        title: _timedOut ? 'Süre doldu!' : (_lastCorrect! ? null : 'Doğru cevap:'),
                        answer: _lastCorrect! ? null : _current.ex.displayAnswer,
                        onContinue: _next,
                      ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The boss entry under a unit on the path, once all its lessons are done.
class UnitBossTile extends StatelessWidget {
  const UnitBossTile({super.key, required this.color, required this.beaten, required this.onTap});

  final Color color;
  final bool beaten;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = beaten ? Brand.accent : color;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: TapCard(
        onTap: onTap,
        selected: true,
        color: c,
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.16)),
              child: Icon(beaten ? Icons.military_tech_rounded : Icons.shield_rounded, color: c, size: 30),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    beaten ? 'Ünite rozeti kazanıldı' : "Ünite Boss'u",
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    beaten
                        ? "Boss'la yeniden kapışabilirsin"
                        : '$bossSize zor soru, süreli. $bossPassCorrect doğru = rozet + $bossXp XP',
                    style: TextStyle(color: Brand.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Brand.muted),
          ],
        ),
      ),
    );
  }
}
