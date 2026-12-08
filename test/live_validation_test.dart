import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';
import 'package:truth_speaks/live.dart';

void main() {
  test('a debate needs a title, description and category within limits', () {
    expect(
      debateProblem(['Une vraie question', 'Assez long', 'Éducation', 'non']),
      isNull,
    );
    expect(
      debateProblem(['Court', '', 'Éducation', 'non']),
      contains('Description'),
    );
    expect(
      debateProblem(['Ab', 'Assez long', 'Éducation', 'non']),
      contains('Titre'),
    );
    expect(
      debateProblem(['Une vraie question', 'x' * 1501, 'Éducation', 'non']),
      contains('1500'),
    );
    expect(
      debateProblem(['Une vraie question', 'Assez long', '  ', 'non']),
      contains('Catégorie'),
    );
  });

  test('a poll needs 2 to 6 non-empty choices', () {
    expect(pollChoices(' Oui \n\n Non \n'), ['Oui', 'Non']);
    expect(pollProblem(['Une question ?', 'Communauté', 'Oui\nNon']), isNull);
    expect(
      pollProblem(['Une question ?', 'Communauté', 'Oui\n\n']),
      contains('2 et 6'),
    );
    expect(
      pollProblem([
        'Une question ?',
        'Communauté',
        List.filled(7, 'Choix').join('\n'),
      ]),
      contains('2 et 6'),
    );
    expect(
      pollProblem(['Une question ?', 'Communauté', 'Oui\n${'x' * 121}']),
      contains('120'),
    );
    expect(
      pollProblem(['Q ?', 'Communauté', 'Oui\nNon']),
      contains('Question'),
    );
  });

  test('only the server rate limit counts as rate limited', () {
    expect(
      isRateLimited(const PostgrestException(message: 'Rate limit')),
      isTrue,
    );
    expect(
      isRateLimited(const PostgrestException(message: 'Unavailable')),
      isFalse,
    );
    expect(isRateLimited(Exception('Rate limit')), isFalse);
  });
}
