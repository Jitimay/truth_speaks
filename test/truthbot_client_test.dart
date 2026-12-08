import 'package:flutter_test/flutter_test.dart';
import 'package:truth_speaks/truthbot_client.dart';

void main() {
  test('history sends the last five turns and only signed answers', () {
    final history = truthBotHistory([
      {'role': 'user', 'answer': 'Première question'},
      {'role': 'assistant', 'answer': 'Ancienne réponse', 'signature': 'a'},
      {'role': 'user', 'answer': 'x' * 500},
      {'role': 'assistant', 'answer': 'Réponse non signée'},
      {'role': 'assistant', 'answer': 'Réponse signée', 'signature': 'sig'},
      {'role': 'user', 'answer': 'Dernière question'},
    ]);
    expect(history, [
      {'role': 'assistant', 'content': 'Ancienne réponse', 'signature': 'a'},
      {'role': 'user', 'content': 'x' * 360},
      {'role': 'assistant', 'content': 'Réponse signée', 'signature': 'sig'},
      {'role': 'user', 'content': 'Dernière question'},
    ]);
  });

  test('replies are always unverified and keep the server signature', () {
    final reply = truthBotReply({
      'answer': 'Vérifie la source.',
      'verification_steps': ['Étape', 3],
      'sources': ['https://inventé.test'],
      'turn_signature': 'sig',
      'safety_note': null,
    });
    expect(reply['state'], 'Affirmation non vérifiée');
    expect(reply['sources'], isEmpty);
    expect(reply['steps'], ['Étape']);
    expect(reply['signature'], 'sig');
    expect(reply.containsKey('safety_note'), isFalse);
    expect(
      () => truthBotReply({'answer': ' ', 'verification_steps': []}),
      throwsFormatException,
    );
  });
}
