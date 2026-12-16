import 'package:flutter/material.dart';

import '../models/course.dart';
import '../theme.dart';
import 'guide_view.dart';
import 'markdown_text.dart';

/// A lesson's rule card ("KURAL"): the rule in a few lines and its examples.
/// Shown inside the lesson before the questions that practise it, and from
/// "Kuralı göster" after a wrong answer.
class RuleCardView extends StatelessWidget {
  const RuleCardView({super.key, required this.rule, this.color, this.mistake});

  final RuleCard rule;

  /// The learner's wrong answer, shown under the rule when the card is
  /// opened from "Kuralı göster".
  final RuleMistake? mistake;

  /// Unit colour for the card's accent; the rule colour when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      key: Key('rule-card-${rule.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          mistake == null ? 'YENİ KURAL' : 'KURAL',
          style: TextStyle(color: p.muted, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1.2),
        ),
        const SizedBox(height: 10),
        GuideCard.topic(
          context,
          title: rule.title,
          topic: GuideTopic.rule,
          unit: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MarkdownText(rule.body, color: color),
              if (rule.examples.isNotEmpty) const SizedBox(height: 8),
              for (final e in rule.examples) ...[
                ExampleBox(en: _en(e), tr: _tr(e)),
                const SizedBox(height: 4),
              ],
              if (rule.tip case final tip?) ...[const SizedBox(height: 8), RuleTipLine(tip: tip)],
            ],
          ),
        ),
        if (mistake case final m?) ...[const SizedBox(height: 14), _MistakeBox(mistake: m)],
      ],
    );
  }

  static String _en(String e) => e.split(' — ').first.trim();
  static String _tr(String e) {
    final i = e.indexOf(' — ');
    return i < 0 ? '' : e.substring(i + 3).trim();
  }
}

/// "Aklında kalsın": a rule's one-line memory hook on a soft amber band with
/// a light bulb, so it stands apart from the explanation.
class RuleTipLine extends StatelessWidget {
  const RuleTipLine({super.key, required this.tip, this.compact = false});

  final String tip;

  /// Smaller text and padding (lists such as the lesson-end recap).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = Brand.tone(p.accent);
    return Container(
      key: const Key('rule-tip'),
      padding: EdgeInsets.all(compact ? 8 : 12),
      decoration: BoxDecoration(
        color: p.accentBg,
        borderRadius: BorderRadius.circular(compact ? 10 : 14),
        border: Border.all(color: p.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_rounded, color: tone, size: compact ? 18 : 22),
          SizedBox(width: compact ? 6 : 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Aklında kalsın: ',
                    style: TextStyle(color: tone, fontWeight: FontWeight.w900),
                  ),
                  TextSpan(text: tip),
                ],
              ),
              style: TextStyle(
                color: p.ink,
                fontWeight: FontWeight.w700,
                fontSize: compact ? 13 : 15,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A wrong answer to show under its rule: what the learner gave, the right
/// answer and, when known, why the learner's answer does not fit.
class RuleMistake {
  const RuleMistake({required this.picked, required this.answer, this.why});

  final String picked;
  final String answer;
  final String? why;
}

class _MistakeBox extends StatelessWidget {
  const _MistakeBox({required this.mistake});

  final RuleMistake mistake;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(IconData icon, Color c, String label, String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: c, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label ',
                  style: TextStyle(color: c, fontWeight: FontWeight.w900),
                ),
                TextSpan(
                  text: text,
                  style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    final why = mistake.why?.trim() ?? '';
    return Container(
      key: const Key('rule-mistake'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.errorBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.error.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SENİN CEVABIN',
            style: TextStyle(color: p.error, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.1),
          ),
          const SizedBox(height: 8),
          row(Icons.close_rounded, p.error, 'Senin cevabın:', mistake.picked),
          const SizedBox(height: 6),
          row(Icons.check_rounded, p.success, 'Doğrusu:', mistake.answer),
          if (why.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Neden yanlış?',
              style: TextStyle(color: p.ink, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(why, style: TextStyle(color: p.ink, height: 1.35)),
          ],
        ],
      ),
    );
  }
}

/// "Kuralı göster": the rule card in a bottom sheet, with the learner's
/// wrong answer under it when [mistake] is given.
Future<void> showRuleSheet(BuildContext context, RuleCard rule, {Color? color, RuleMistake? mistake}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: RuleCardView(rule: rule, color: color, mistake: mistake),
        ),
      ),
    );
