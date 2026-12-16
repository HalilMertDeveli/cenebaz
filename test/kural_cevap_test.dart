// A fill-in or word-pick question tells the lesson which word was picked,
// so "Kuralı göster" can show the learner's own wrong answer.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingora/exercises/fill_blank_exercise.dart';
import 'package:lingora/models/course.dart';

void main() {
  testWidgets('a fill-in question reports the picked word', (tester) async {
    final ex = Exercise.fromJson({
      'type': 'fillBlank',
      'text': 'Good ___!',
      'answer': 'morning',
      'choices': ['morning', 'thanks', 'hello'],
    });
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FillBlankExercise(ex: ex, locked: false, onReady: (_) {}, onText: (t) => picked = t),
        ),
      ),
    );
    await tester.tap(find.text('hello'));
    await tester.pump();
    expect(picked, 'hello');
  });
}
