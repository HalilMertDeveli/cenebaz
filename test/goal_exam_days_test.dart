// The goal picker offers the official ÖSYM YDS days of 2027 with one tap
// and hides days already past.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/goals/goal_picker.dart';
import 'package:lingora/goals/learn_goal.dart';

Future<LearnGoal?> _pump(WidgetTester tester, DateTime now) async {
  LearnGoal? changed;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: GoalPicker(
            goal: const LearnGoal(kind: GoalKind.exam),
            now: now,
            onChanged: (g) => changed = g,
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('goal-exam-day-2027-11-21')));
  return changed;
}

void main() {
  test('official YDS days are real dates in day-key form', () {
    for (final o in officialExamDays[GoalExam.yds]!) {
      expect(goalDayKey(DateTime.parse(o.day)), o.day);
    }
  });

  testWidgets('one tap sets the exam day; past days are not offered', (tester) async {
    final g = await _pump(tester, DateTime(2027, 4, 2));
    expect(g?.examDate, '2027-11-21');
    expect(g?.kind, GoalKind.exam);
    expect(find.byKey(const ValueKey('goal-exam-day-2027-03-28')), findsNothing);
  });
}
