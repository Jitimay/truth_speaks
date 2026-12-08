// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase/supabase.dart';
import 'package:truth_speaks/community_ui.dart';
import 'package:truth_speaks/design.dart';
import 'package:truth_speaks/l10n/app_localizations.dart';
import 'package:truth_speaks/live.dart';

import 'live_auth_test.dart' show savedSession;

void main() {
  testWidgets('online mode uses the shared demo UI with backend content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = (await tester.runAsync(() async {
      final client = SupabaseClient(
        'https://example.test',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          final Object data = switch (request.url.path) {
            '/rest/v1/rpc/debate_feed' => [
              {
                'id': 'debate',
                'title': 'Un débat en ligne',
                'body': 'Vérifier la source',
                'category': 'Éducation',
                'author_name': 'Aline',
                'comment_count': 1,
              },
            ],
            '/rest/v1/rpc/poll_feed' => [
              {
                'id': 'poll',
                'question': 'Un sondage en ligne ?',
                'category': 'Éducation',
                'options': [
                  {'id': 'yes', 'label': 'Oui', 'votes': 3},
                  {'id': 'no', 'label': 'Non', 'votes': 1},
                ],
              },
            ],
            '/rest/v1/alerts' => [
              {
                'id': 'alert',
                'title': 'Une alerte en ligne',
                'claim': 'Une affirmation à examiner',
                'explanation': 'Une explication',
                'verification': 'caution',
                'fictional': false,
              },
            ],
            '/rest/v1/profiles' => [
              {'display_name': 'Aline'},
            ],
            _ => [],
          };
          return http.Response(
            jsonEncode(data),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      await client.auth.recoverSession(
        savedSession(expiresIn: const Duration(hours: 1)),
      );
      return client;
    }))!;
    addTearDown(client.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: truthTheme(),
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: LiveCommunity(client: client, onSignOut: () async {}),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder tab(String label) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );

    expect(find.byType(TruthNavigation), findsOneWidget);
    expect(find.byType(HomeAlert), findsOneWidget);
    expect(find.text('Un débat en ligne'), findsOneWidget);
    await tap(find.text('Consulter les alertes'));
    expect(find.text('Une alerte en ligne'), findsOneWidget);
    await tap(find.widgetWithText(FilterChip, 'Fausses'));
    expect(find.text('Une alerte en ligne'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tap(tab('Sondages'));
    expect(find.byType(PollResultsCard), findsOneWidget);
    expect(find.text('75 %'), findsOneWidget);

    await tap(tab('TruthBot'));
    expect(find.byType(TruthBotBanner), findsOneWidget);
    await tap(tab('Profil'));
    expect(find.text('Comptes bloqués'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
