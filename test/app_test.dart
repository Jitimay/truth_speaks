// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truth_speaks/demo.dart';
import 'package:truth_speaks/main.dart';

class MemoryRepository implements DemoRepository {
  Record? record;
  @override
  Record? load() => record;
  @override
  Future<void> save(Record snapshot) async => record = snapshot;
}

void main() {
  testWidgets('demo navigation, filtered alerts, voting and chat', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = MemoryRepository();
    await tester.pumpWidget(TruthSpeaks(repository: repository));

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Entrer dans la démo'));
    expect(find.text('Ton Impact'), findsOneWidget);
    await tap(find.text('Alertes Info - Burundi'));
    await tap(find.widgetWithText(FilterChip, 'Fausses'));
    expect(find.text('Une bibliothèque de nuages ?'), findsOneWidget);
    expect(find.text('Un jardin sur la lune ?'), findsNothing);
    await tap(find.text('Une bibliothèque de nuages ?'));
    expect(find.text('Éléments de vérification'), findsOneWidget);
    await tap(find.text('Débats'));
    expect(find.text('Créer un débat'), findsOneWidget);
    await tap(find.text('Sondages'));
    await tap(find.text('Ouvrir le sondage'));
    await tap(find.text('La date'));
    expect(find.text('9 vote(s) · Tu as voté'), findsOneWidget);
    await tap(find.text('La source'));
    expect(repository.record!['polls'][0]['vote'], 1);
    await tap(find.text('TruthBot').last);
    await tester.enterText(
      find.byType(TextField),
      'Comment vérifier une photo ?',
    );
    await tap(find.byTooltip('Envoyer à TruthBot'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Affirmation non vérifiée'), findsOneWidget);
    expect(find.text('Étapes de vérification'), findsOneWidget);
    expect(
      find.text('Retrouve la première publication de l’image.'),
      findsOneWidget,
    );
    await tap(find.text('Profil').last);
    expect(find.text('Ton Impact'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('local debate, anonymous comment and moderation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = MemoryRepository();
    await tester.pumpWidget(TruthSpeaks(repository: repository));
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Entrer dans la démo'));
    await tap(find.text('Débats'));
    await tap(
      find.text('Comment vérifier une information avant de la partager ?'),
    );
    await tap(find.widgetWithText(FilterChip, 'Anonyme'));
    await tester.enterText(find.byType(TextField), 'Je vérifie la date.');
    await tap(find.byTooltip('Envoyer le commentaire'));
    expect(find.text('Je vérifie la date.'), findsOneWidget);
    final comment = repository.record!['debates'][0]['comments'][0] as Record;
    expect(comment['author'], 'Anonyme');
    expect(comment.containsValue('Participant'), isFalse);
    await tap(find.text('J’aime · 0'));
    expect(find.text('J’aime · 1'), findsOneWidget);
    await tap(find.byTooltip('Actions du débat'));
    await tap(find.text('Signaler').last);
    await tester.enterText(
      find.widgetWithText(TextField, 'Motif'),
      'Exercice de révision',
    );
    await tap(find.text('Enregistrer'));
    await tap(find.text('Profil').last);
    await tester.scrollUntilVisible(find.text('Révision locale · Démo'), 250);
    await tap(find.text('Révision locale · Démo'));
    expect(find.text('Exercice de révision'), findsOneWidget);
    await tap(find.text('Masquer'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Justification'),
      'Test de la file locale',
    );
    await tap(find.text('Enregistrer'));
    expect(find.text('Masqué'), findsOneWidget);
    expect(repository.record!['debates'][0]['hidden'], isTrue);
  });
  testWidgets('notifications open alerts and the challenge updates impact', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = MemoryRepository();
    await tester.pumpWidget(TruthSpeaks(repository: repository));
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Entrer dans la démo'));
    await tap(find.byTooltip('Notifications'));
    await tap(find.text('Un exercice est disponible'));
    expect(find.text('Éléments de vérification'), findsOneWidget);
    expect(repository.record!['read'], ['alert']);
    await tap(find.text('Accueil'));
    final challenge = find.text('Vrai ou faux ? Comment vérifier ?');
    await tester.scrollUntilVisible(challenge, 250);
    await tap(challenge);
    await tap(find.text('Participer'));
    await tester.enterText(
      find.byType(TextField).first,
      'Chercher une annonce datée.',
    );
    await tap(find.text('Enregistrer'));
    expect(find.text('Exercice terminé'), findsOneWidget);
    expect(repository.record!['completed'], isTrue);
    expect(
      repository.record!['challengeResponse'][0],
      'Chercher une annonce datée.',
    );
  });
}
