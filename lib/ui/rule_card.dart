import 'package:flutter/material.dart';

import '../models/course.dart';
import '../theme.dart';
import 'guide_view.dart';
import 'markdown_text.dart';

/// A lesson's rule card ("KURAL"): the rule in a few lines and its examples.
/// Shown inside the lesson before the questions that practise it, and from
/// "Kuralı göster" after a wrong answer.
class RuleCardView extends StatelessWidget {
  const RuleCardView({super.key, required this.rule, this.color});

  final RuleCard rule;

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
          'YENİ KURAL',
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
            ],
          ),
        ),
      ],
    );
  }

  static String _en(String e) => e.split(' — ').first.trim();
  static String _tr(String e) {
    final i = e.indexOf(' — ');
    return i < 0 ? '' : e.substring(i + 3).trim();
  }
}

/// "Kuralı göster": the rule card in a bottom sheet.
Future<void> showRuleSheet(BuildContext context, RuleCard rule, {Color? color}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: RuleCardView(rule: rule, color: color),
    ),
  ),
);
