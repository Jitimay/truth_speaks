import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'demo.dart';

const _local = bool.fromEnvironment('TRUTHBOT_LOCAL');
const _hosted = String.fromEnvironment('TRUTHBOT_URL');
final _endpoint = _truthBotEndpoint();

Uri? _truthBotEndpoint() {
  if (kIsWeb) return null;
  final hosted = Uri.tryParse(_hosted);
  if (hosted != null &&
      hosted.scheme == 'https' &&
      hosted.host.isNotEmpty &&
      hosted.userInfo.isEmpty &&
      !hosted.hasFragment) {
    return hosted;
  }
  if (_local && kDebugMode && defaultTargetPlatform == TargetPlatform.android) {
    return Uri.http('10.0.2.2:8877', '/truthbot');
  }
  return null;
}

bool get truthBotOnlineEnabled => _endpoint != null;

/// The turns sent to a TruthBot server: the last five, oldest first.
///
/// Assistant turns are sent only with the signature the server issued for
/// them; the server ignores unsigned or altered assistant turns.
List<Record> truthBotHistory(Iterable<Record> messages) => [
  for (final message in messages.toList().reversed.take(5).toList().reversed)
    if (message['role'] == 'user')
      {
        'role': 'user',
        'content': String.fromCharCodes(
          (message['answer'] as String).runes.take(360),
        ),
      }
    else if (message case {
      'role': 'assistant',
      'turn_context': final String context,
      'context_signature': final String signature,
    })
      {'role': 'assistant', 'content': context, 'signature': signature}
    else if (message['role'] == 'assistant' && message['signature'] is String)
      {
        'role': 'assistant',
        'content': message['answer'],
        'signature': message['signature'],
      },
];

Future<Record> askTruthBot(List<Record> messages) async {
  final endpoint = _endpoint;
  if (endpoint == null) throw StateError('TruthBot endpoint is missing.');
  final response = await http
      .post(
        endpoint,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'messages': truthBotHistory(messages)}),
      )
      .timeout(const Duration(seconds: 16));
  if (response.statusCode != 200) {
    throw TruthBotRequestError(response.statusCode);
  }
  return truthBotReply(jsonDecode(utf8.decode(response.bodyBytes)) as Record);
}

/// Converts a server reply into a stored chat message.
Record truthBotReply(Record data) {
  final answer = data['answer'];
  final steps = data['verification_steps'];
  if (answer is! String || answer.trim().isEmpty || steps is! List) {
    throw const FormatException('Invalid TruthBot reply');
  }
  return {
    'role': 'assistant',
    'answer': answer,
    'steps': steps.whereType<String>().toList(),
    'sources': <String>[],
    if (data['turn_signature'] case final String signature)
      'signature': signature,
    if (data['turn_context'] is String &&
        data['context_signature'] is String) ...{
      'turn_context': data['turn_context'],
      'context_signature': data['context_signature'],
    },
    if (data['safety_note'] case final String note) 'safety_note': note,
  };
}

class TruthBotRequestError implements Exception {
  const TruthBotRequestError(this.status);
  final int status;
}
