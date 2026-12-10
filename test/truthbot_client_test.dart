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

  test('replies keep the server signature without adding a status label', () {
    final reply = truthBotReply({
      'answer': 'Vérifie la source.',
      'verification_steps': ['Étape', 3],
      'sources': ['https://inventé.test'],
      'turn_signature': 'sig',
      'turn_context': 'Vérifie la source.\n1. Étape',
      'context_signature': 'context-sig',
      'safety_note': null,
    });
    expect(reply.containsKey('state'), isFalse);
    expect(reply['sources'], isEmpty);
    expect(reply['steps'], ['Étape']);
    expect(reply['signature'], 'sig');
    expect(truthBotHistory([reply]).single, {
      'role': 'assistant',
      'content': 'Vérifie la source.\n1. Étape',
      'signature': 'context-sig',
    });
    expect(reply.containsKey('safety_note'), isFalse);
    expect(
      () => truthBotReply({'answer': ' ', 'verification_steps': []}),
      throwsFormatException,
    );
  });
}
