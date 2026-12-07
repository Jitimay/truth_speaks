import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

const alerts = [
  (
    'Une bibliothèque de nuages ?',
    'Une affiche fictive promet de prêter des nuages en boîte. La mention « atelier imaginaire » figure sur l’affiche.',
    'Fausses',
  ),
  (
    'Un jardin sur la lune ?',
    'Cet exercice inventé ne fournit ni auteur ni date. Il faut retrouver le document original.',
    'À vérifier',
  ),
  (
    'Un atelier au village imaginaire',
    'Dans cet exercice, les deux organisateurs fictifs publient le même programme daté.',
    'Confirmées',
  ),
  (
    'Un prix contre un code secret',
    'Dans cette simulation, un message demande un code personnel pour réclamer un prix.',
    'Prudence',
  ),
];

typedef Record = Map<String, dynamic>;

abstract interface class DemoRepository {
  Record? load();
  Future<void> save(Record snapshot);
}

class PreferencesRepository implements DemoRepository {
  PreferencesRepository(this.preferences);
  final SharedPreferences preferences;
  static const key = 'truthspeaks.demo.v1';

  @override
  Record? load() {
    final data = preferences.getString(key);
    return data == null ? null : jsonDecode(data) as Record;
  }

  @override
  Future<void> save(Record snapshot) async {
    if (!await preferences.setString(key, jsonEncode(snapshot))) {
      throw StateError('Enregistrement impossible');
    }
  }
}

Record seed() => {
  'entered': false,
  'name': 'Participant',
  'dates': <String>[],
  'completed': false,
  'read': <String>[],
  'notifications': true,
  'blocked': <String>[],
  'reports': <Record>[],
  'debates': [
    {
      'id': 'welcome',
      'title': 'Comment vérifier une information avant de la partager ?',
      'body':
          'Dans cet exercice fictif, un message circule sans lien ni date. Quelle serait ta première étape ?',
      'category': 'Éducation',
      'author': 'Aline · personnage fictif',
      'comments': <Record>[],
      'liked': false,
    },
    {
      'id': 'dialogue',
      'title': 'Comment mieux écouter les opinions différentes ?',
      'body': 'Partage une pratique qui aide à garder un échange respectueux.',
      'category': 'Dialogue',
      'author': 'Sam · personnage fictif',
      'comments': <Record>[],
      'liked': false,
    },
  ],
  'polls': [
    {
      'id': 'sources',
      'title': 'Quel indice vérifies-tu en premier ?',
      'category': 'Éducation',
      'choices': ['La source', 'La date', 'Le contexte'],
      'counts': [4, 2, 2],
      'vote': null,
    },
  ],
  'chat': <Record>[],
};

String localDay([int offset = 0]) => DateTime.now()
    .toUtc()
    .add(Duration(hours: 2, days: offset))
    .toIso8601String()
    .substring(0, 10);

class DemoCubit extends Cubit<Record> {
  DemoCubit(this.repository) : super(repository.load() ?? seed());
  final DemoRepository repository;
  Future<void> _pending = Future.value();
  final errors = StreamController<void>.broadcast();
  int _sequence = 0;

  String id() => '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
  List<Record> rows(String key) => (state[key] as List).cast<Record>();
  Record? find(String key, String id) =>
      rows(key).where((row) => row['id'] == id).firstOrNull;

  void update(void Function(Record snapshot) edit, {bool activity = false}) {
    final next = jsonDecode(jsonEncode(state)) as Record;
    edit(next);
    if (activity && !(next['dates'] as List).contains(localDay())) {
      next['dates'].add(localDay());
    }
    emit(next);
    _pending = _pending.then((_) => repository.save(next)).catchError((
      Object error,
    ) {
      if (!errors.isClosed) errors.add(null);
    });
  }

  void change(
    String collection,
    String id,
    void Function(Record row) edit, {
    bool activity = false,
  }) {
    update((next) {
      final row = (next[collection] as List)
          .cast<Record>()
          .where((row) => row['id'] == id)
          .firstOrNull;
      if (row != null) edit(row);
    }, activity: activity);
  }

  static bool closed(Record poll) {
    final closing = poll['closes'] as String?;
    return closing != null && !DateTime.parse(closing).isAfter(DateTime.now());
  }

  bool vote(String id, int option) {
    final poll = find('polls', id);
    if (poll == null ||
        closed(poll) ||
        poll['vote'] != null ||
        option < 0 ||
        option >= (poll['choices'] as List).length) {
      return false;
    }
    change('polls', id, (row) {
      row['vote'] = option;
      row['counts'][option] = (row['counts'][option] as int) + 1;
    }, activity: true);
    return true;
  }

  void completeChallenge([List<String>? response]) {
    if (state['completed'] == true) return;
    update((next) {
      next['completed'] = true;
      if (response != null) next['challengeResponse'] = response;
    }, activity: true);
  }

  int get streak {
    final dates = state['dates'] as List;
    var offset = dates.contains(localDay()) ? 0 : -1;
    final start = offset;
    while (dates.contains(localDay(offset))) {
      offset--;
    }
    return start - offset;
  }

  @override
  Future<void> close() async {
    await _pending;
    await errors.close();
    await super.close();
  }
}

Record simulatedAnswer(String input) {
  final text = input.toLowerCase();
  final steps = text.contains('image') || text.contains('photo')
      ? [
          'Retrouve la première publication de l’image.',
          'Compare la date, le lieu et la légende avec le contexte original.',
        ]
      : [
          'Remonte au document original et identifie son auteur.',
          'Cherche une confirmation indépendante et compare les dates.',
        ];
  return {
    'role': 'assistant',
    'answer':
        'As-tu la source, la date et le contexte du message ? Je n’ai consulté aucune preuve externe pour cet exercice.',
    'state': 'Affirmation non vérifiée',
    'steps': steps,
    'sources': <String>[],
  };
}
