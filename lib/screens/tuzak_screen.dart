import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/progress.dart';
import '../data/tuzak.dart';
import '../theme.dart';
import '../ui/mascot.dart';
import '../ui/motion.dart';

/// "Tuzağı yakala" (lib/data/tuzak.dart): [tuzakSeconds]-second rounds of
/// sentences with one wrong word. Tap the wrong word: a catch scores and shows
/// the fix and why; a miss shows the right word. The clock waits while the
/// explanation is on screen. No hearts, no penalty.
class TuzakScreen extends ConsumerStatefulWidget {
  const TuzakScreen({super.key, this.random});

  /// Fixed order for tests.
  final Random? random;

  /// How long the explanation stays after a catch / a miss.
  static const caughtPause = Duration(milliseconds: 2200);
  static const missedPause = Duration(milliseconds: 3200);

  @override
  ConsumerState<TuzakScreen> createState() => _TuzakScreenState();
}

enum _Phase { intro, play, end }

class _TuzakScreenState extends ConsumerState<TuzakScreen> {
  _Phase _phase = _Phase.intro;
  List<TuzakItem> _deck = const [];
  int _pos = 0;
  int _score = 0;
  int _answered = 0;
  int _shake = 0;

  /// Tenths of a second left in the round.
  int _left = tuzakSeconds * 10;
  Timer? _clock;
  Timer? _advance;

  /// The word tapped on the current sentence (null while looking).
  int? _tapped;

  // End of round.
  int _best = 0;
  bool _record = false;
  int _xp = 0;

  TuzakItem get _item => _deck[_pos];

  @override
  void dispose() {
    _clock?.cancel();
    _advance?.cancel();
    super.dispose();
  }

  void _start(List<TuzakItem> all) {
    _clock?.cancel();
    _advance?.cancel();
    setState(() {
      _deck = tuzakDeck(all, kid: context.isKid, random: widget.random);
      _pos = 0;
      _score = 0;
      _answered = 0;
      _tapped = null;
      _left = tuzakSeconds * 10;
      _phase = _Phase.play;
    });
    _clock = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || _tapped != null) return; // paused while explaining
      setState(() => _left--);
      if (_left <= 0) _end();
    });
  }

  void _tap(int i) {
    if (_tapped != null || _phase != _Phase.play) return;
    final caught = i == _item.wrongIndex;
    setState(() {
      _tapped = i;
      _answered++;
      if (caught) {
        _score++;
      } else {
        _shake++;
      }
    });
    if (caught) {
      SessionFx.correct();
    } else {
      SessionFx.wrong();
    }
    _advance = Timer(caught ? TuzakScreen.caughtPause : TuzakScreen.missedPause, _next);
  }

  void _next() {
    _advance?.cancel();
    if (!mounted || _phase != _Phase.play) return;
    setState(() {
      _tapped = null;
      _pos++;
      // Ran through the deck: a fresh order.
      if (_pos >= _deck.length) {
        _deck = tuzakDeck(_deck, kid: context.isKid, random: widget.random);
        _pos = 0;
      }
    });
  }

  void _end() {
    _clock?.cancel();
    _advance?.cancel();
    if (_phase != _Phase.play) return;
    final prefs = ref.read(prefsProvider);
    final record = recordTuzakScore(prefs, _score);
    var xp = 0;
    if (_answered > 0) {
      xp = ref
          .read(progressProvider.notifier)
          .completeNode(
            tuzakNodeId,
            xp: tuzakXp(_score),
            answered: _answered,
            correct: _score,
            perfect: _score == _answered && _score > 0,
          )
          .xp;
    }
    if (record) SessionFx.celebrate();
    setState(() {
      _phase = _Phase.end;
      _record = record && _score > 0;
      _best = tuzakBest(prefs);
      _xp = xp;
    });
  }

  void _close() {
    _clock?.cancel();
    _advance?.cancel();
    Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------- views

  Widget _topBar() {
    final secs = (_left / 10).ceil();
    final low = secs <= 10;
    return Row(
      children: [
        IconButton(
          key: const Key('tuzak-close'),
          tooltip: 'Kapat',
          icon: Icon(Icons.close, color: Brand.muted),
          onPressed: _close,
        ),
        if (_phase == _Phase.play) ...[
          Expanded(
            child: GlossyProgress(
              value: _left / (tuzakSeconds * 10),
              color: low ? Brand.error : Brand.accent,
            ),
          ),
          const SizedBox(width: 12),
          Icon(Icons.timer_rounded, color: low ? Brand.error : Brand.accent),
          const SizedBox(width: 4),
          SizedBox(
            width: 30,
            child: Text(
              '$secs',
              key: const Key('tuzak-clock'),
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: low ? Brand.error : Brand.ink,
              ),
            ),
          ),
        ] else
          const Spacer(),
      ],
    );
  }

  Widget _intro(AsyncValue<List<TuzakItem>> items) {
    final best = tuzakBest(ref.read(prefsProvider));
    final all = items.value;
    return Column(
      key: const Key('tuzak-intro'),
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: Mascot(mood: Mood.think, size: 120, decorative: true)),
        const SizedBox(height: 16),
        Text('Tuzağı yakala', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        Text(
          'Her cümlede tek bir yanlış kelime var. Bul ve dokun!\n'
          '$tuzakSeconds saniyede kaç tuzak yakalayabilirsin?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Brand.muted, height: 1.4),
        ),
        if (best > 0) ...[
          const SizedBox(height: 12),
          Text(
            'En iyi skorun: $best',
            key: const Key('tuzak-intro-best'),
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, color: Brand.accent),
          ),
        ],
        const SizedBox(height: 24),
        if (items.hasError)
          Text(
            'Sorular yüklenemedi.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Brand.error),
          )
        else
          PressableButton(
            key: const Key('tuzak-start'),
            label: 'BAŞLA',
            color: Brand.accent,
            onPressed: all == null || all.isEmpty ? null : () => _start(all),
          ),
      ],
    );
  }

  Widget _word(int i, String token) {
    final p = context.palette;
    final item = _item;
    final shown = _tapped != null;
    final isWrong = i == item.wrongIndex;
    final missed = shown && i == _tapped && !isWrong;
    // After a tap the trap is marked: green when caught, the fix shown in it.
    final Color? tone = !shown
        ? null
        : isWrong
        ? (_tapped == i ? p.success : p.accent)
        : (missed ? p.error : null);
    final text = shown && isWrong ? item.fixed.split(RegExp(r'\s+'))[i] : token;
    return Semantics(
      button: !shown,
      child: Material(
        color: tone == null ? p.card : tone.withValues(alpha: 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: tone ?? p.line, width: tone == null ? 1.5 : 2.5),
        ),
        child: InkWell(
          key: Key('tuzak-word-$i'),
          borderRadius: BorderRadius.circular(12),
          onTap: shown ? null : () => _tap(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: tone ?? p.ink),
                ),
                if (shown && isWrong)
                  Text(
                    token,
                    style: TextStyle(
                      fontSize: 13,
                      color: p.muted,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: p.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _play() {
    final item = _item;
    final words = item.words;
    final shown = _tapped != null;
    final caught = shown && _tapped == item.wrongIndex;
    return Column(
      key: ValueKey('tuzak-play-$_pos'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Brand.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                item.level,
                style: TextStyle(color: Brand.primary, fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Yanlış kelimeye dokun',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w700),
              ),
            ),
            PopIn(
              key: ValueKey('score-$_score'),
              from: 0.7,
              child: Text(
                '✓ $_score',
                key: const Key('tuzak-score'),
                style: TextStyle(color: Brand.success, fontWeight: FontWeight.w900, fontSize: 18),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Shake(
          trigger: _shake,
          child: Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [for (final (i, w) in words.indexed) _word(i, w)],
          ),
        ),
        const SizedBox(height: 24),
        if (shown)
          PopIn(
            from: 0.9,
            child: Container(
              key: const Key('tuzak-feedback'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: caught ? Brand.successBg : Brand.errorBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caught ? 'Yakaladın!' : 'Tuzak buradaydı: ${item.wrongWord} → ${item.correct}',
                    style: TextStyle(
                      color: caught ? Brand.success : Brand.error,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.fixed,
                    style: TextStyle(fontWeight: FontWeight.w700, color: Brand.ink, fontSize: 15),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.why,
                    key: const Key('tuzak-why'),
                    style: TextStyle(color: Brand.ink, height: 1.35),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const Key('tuzak-next'),
                      onPressed: _next,
                      child: const Text('Sonraki', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _endView(List<TuzakItem> all) => Column(
    key: const Key('tuzak-end'),
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(child: Mascot(mood: _score > 0 ? Mood.joy : Mood.calm, size: 120, decorative: true)),
      const SizedBox(height: 12),
      Text(
        _record ? 'Yeni rekor!' : 'Süre bitti!',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 16),
      Center(
        child: CountUp(
          key: const Key('tuzak-final'),
          value: _score,
          suffix: ' tuzak',
          style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Brand.success),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'En iyi skorun: $_best',
        key: const Key('tuzak-best'),
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w800, color: Brand.accent, fontSize: 16),
      ),
      if (_xp > 0) ...[
        const SizedBox(height: 6),
        Text(
          '+$_xp XP',
          key: const Key('tuzak-xp'),
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w900, color: Brand.xp, fontSize: 18),
        ),
      ],
      const SizedBox(height: 28),
      PressableButton(
        key: const Key('tuzak-again'),
        label: 'TEKRAR OYNA',
        color: Brand.accent,
        onPressed: () => _start(all),
      ),
      const SizedBox(height: 12),
      PressableButton(key: const Key('tuzak-done'), label: 'BİTİR', outlined: true, onPressed: _close),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(tuzakItemsProvider);
    final Widget body = switch (_phase) {
      _Phase.intro => _intro(items),
      _Phase.play => SingleChildScrollView(child: _play()),
      _Phase.end => _record ? TeaCelebration(child: _endView(items.value!)) : _endView(items.value!),
    };
    return Scaffold(
      key: const Key('tuzak-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              _topBar(),
              const SizedBox(height: 12),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
