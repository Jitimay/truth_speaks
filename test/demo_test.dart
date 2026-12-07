import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:truth_speaks/demo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'vote is unique, rejects closed polls, and persists after restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repo = PreferencesRepository(await SharedPreferences.getInstance());
      final demo = DemoCubit(repo);
      expect(demo.vote('sources', -1), isFalse);
      expect(demo.vote('sources', 1), isTrue);
      expect(demo.vote('sources', 0), isFalse);
      demo.update(
        (next) => next['polls'].add({
          'id': 'closed',
          'vote': null,
          'closes': '2020-01-01T00:00:00Z',
          'counts': [0, 0],
          'choices': ['A', 'B'],
        }),
      );
      expect(demo.vote('closed', 0), isFalse);
      demo.completeChallenge();
      demo.completeChallenge();
      await demo.close();
      final restored = DemoCubit(repo);
      expect(restored.find('polls', 'sources')!['counts'], [4, 3, 2]);
      expect(restored.vote('sources', 2), isFalse);
      expect(restored.state['completed'], isTrue);
      expect(restored.streak, 1);
      await restored.close();
    },
  );

  test('simulated answers adapt their steps and never invent sources', () {
    final photo = simulatedAnswer('Comment vérifier cette photo ?');
    expect(photo['state'], 'Affirmation non vérifiée');
    expect(photo['sources'], isEmpty);
    expect(photo['steps'], isNot(simulatedAnswer('Un message')['steps']));
  });
}
