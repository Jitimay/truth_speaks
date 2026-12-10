// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase/supabase.dart';

import 'community_ui.dart';
import 'design.dart';
import 'live_auth.dart';
import 'truthbot_client.dart' show truthBotHistory, truthBotReply;
import 'truthbot_message.dart';

const liveUrl = String.fromEnvironment('SUPABASE_URL');
const liveKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
bool get liveConfigured =>
    Uri.tryParse(liveUrl)?.scheme == 'https' && liveKey.isNotEmpty;

typedef Json = Map<String, dynamic>;

class LivePage extends StatefulWidget {
  const LivePage({
    super.key,
    this.sessionStore = const SecureSessionStore(),
    this.startWithGoogle = false,
  });
  final SessionStore sessionStore;
  final bool startWithGoogle;
  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  late final client = SupabaseClient(
    liveUrl,
    liveKey,
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
  late final persistence = SessionPersistence(client.auth, widget.sessionStore);
  late final StreamSubscription<AuthState> authChanges;
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool restoring = true;
  bool restoreFailed = false;
  String? error;

  @override
  void initState() {
    super.initState();
    persistence;
    authChanges = client.auth.onAuthStateChange.listen((_) {
      if (mounted) setState(() {});
    }, onError: (Object _) {});
    if (widget.startWithGoogle && googleSignInConfigured) {
      // An explicit sign-in must show the chooser even if a session is saved.
      restoring = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(signInWithGoogle());
      });
    } else {
      unawaited(restore());
    }
  }

  @override
  void dispose() {
    unawaited(authChanges.cancel());
    unawaited(persistence.dispose());
    email.dispose();
    password.dispose();
    unawaited(client.dispose());
    super.dispose();
  }

  Future<void> restore() async {
    setState(() {
      restoring = true;
      restoreFailed = false;
      error = null;
    });
    try {
      await persistence.restore();
    } catch (_) {
      if (mounted) {
        setState(() {
          restoreFailed = true;
          error = 'Reconnexion impossible. Vérifie ta connexion.';
        });
      }
    } finally {
      if (mounted) setState(() => restoring = false);
    }
  }

  Future<void> signInWithGoogle() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await GoogleAuth.instance.signIn(client.auth);
    } on AuthException {
      if (mounted) {
        setState(() => error = 'Connexion Google refusée par le service.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Connexion Google impossible. Vérifie ta connexion puis réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> signOut() async {
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } finally {
      await GoogleAuth.instance.signOut();
      await persistence.flush();
      if (mounted) setState(() {});
    }
  }

  Future<void> authenticate({bool signUp = false}) async {
    if (busy) return;
    if (!email.text.contains('@') || password.text.length < 8) {
      setState(
        () => error =
            'Saisis une adresse e-mail et un mot de passe de huit caractères minimum.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = signUp
          ? await client.auth
                .signUp(email: email.text.trim(), password: password.text)
                .timeout(const Duration(seconds: 15))
          : await client.auth
                .signInWithPassword(
                  email: email.text.trim(),
                  password: password.text,
                )
                .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      password.clear();
      setState(
        () => error = auth.session == null
            ? 'Confirme ton adresse e-mail, puis connecte-toi.'
            : null,
      );
    } on AuthException {
      if (mounted) {
        setState(
          () => error =
              'Connexion impossible. Vérifie tes identifiants ou confirme ton adresse e-mail.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Service indisponible. Vérifie ta connexion puis réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> recoverPassword() async {
    if (busy) return;
    final recovery = PasswordRecovery(client.auth);
    final address = await liveForm(
      context,
      'Mot de passe oublié',
      ['Adresse e-mail'],
      initial: [email.text.trim()],
    );
    if (address == null || !mounted) return;
    if (!address.single.contains('@')) {
      setState(() => error = 'Saisis une adresse e-mail valide.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await recovery.sendCode(address.single);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Envoi du code impossible. Réessaie dans quelques minutes.';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    email.text = address.single;
    final fields = await liveForm(context, 'Code envoyé à ${address.single}', [
      'Code à 6 chiffres',
      'Nouveau mot de passe',
    ]);
    if (fields == null || !mounted) return;
    if (!PasswordRecovery.validCode(fields[0]) ||
        !PasswordRecovery.validPassword(fields[1])) {
      setState(
        () => error =
            'Saisis le code à 6 chiffres et un mot de passe de huit caractères minimum.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await recovery.reset(
        email: address.single,
        code: fields[0],
        newPassword: fields[1],
      );
      if (mounted) message(context, 'Mot de passe modifié.');
    } on AuthException catch (failure) {
      if (mounted) {
        setState(
          () => error = switch (failure.code) {
            'same_password' => 'Choisis un mot de passe différent de l’ancien.',
            'weak_password' => 'Ce mot de passe est trop faible.',
            _ => 'Code invalide ou expiré. Demande un nouveau code.',
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Service indisponible. Vérifie ta connexion puis réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (client.auth.currentSession != null) {
      return LiveCommunity(client: client, onSignOut: signOut);
    }
    return CommunityPage(
      title: 'TruthSpeaks',
      brand: true,
      children: [
        heading('Connexion', 22),
        const SizedBox(height: 8),
        const Text('Connecte-toi pour participer aux débats et aux sondages.'),
        const SizedBox(height: 16),
        if (googleSignInConfigured) ...[
          FilledButton.tonalIcon(
            onPressed: busy ? null : signInWithGoogle,
            icon: const Icon(Icons.account_circle_outlined),
            label: const Text('Continuer avec Google'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'ou avec ton adresse e-mail',
              textAlign: TextAlign.center,
            ),
          ),
        ],
        TextField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Adresse e-mail'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Mot de passe'),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(error!),
          ),
        if (restoreFailed)
          TextButton(
            onPressed: busy ? null : restore,
            child: const Text('Réessayer la reconnexion'),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy ? null : () => authenticate(),
          child: const Text('Se connecter par e-mail'),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => authenticate(signUp: true),
          child: const Text('Créer un compte'),
        ),
        TextButton(
          onPressed: busy ? null : recoverPassword,
          child: const Text('Mot de passe oublié ?'),
        ),
        if (busy) const LinearProgressIndicator(),
      ],
    );
  }
}

class LiveCommunity extends StatefulWidget {
  const LiveCommunity({
    super.key,
    required this.client,
    required this.onSignOut,
  });
  final SupabaseClient client;
  final Future<void> Function() onSignOut;
  @override
  State<LiveCommunity> createState() => _LiveCommunityState();
}

class _LiveCommunityState extends State<LiveCommunity> {
  int index = 0;
  Future<List<Json>>? feed;
  late Future<List<Json>> homeDebates = loadPreview(1);
  late Future<List<Json>> homeBulletin = loadPreview(3);
  late Future<List<Json>> homePolls = loadPreview(2);
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  SupabaseClient get client => widget.client;

  Future<List<Json>> load(int tab) async {
    final Future<dynamic> request = switch (tab) {
      0 =>
        client
            .from('alerts')
            .select(
              'id,title,claim,explanation,verification,published_at,verified_at,correction_note,fictional',
            )
            .order('published_at', ascending: false)
            .limit(30),
      1 => client.rpc('debate_feed', params: {'page_size': 30}),
      2 => client.rpc('poll_feed', params: {'page_size': 30}),
      3 =>
        client
            .from('daily_bulletins')
            .select('edition,title,summary,sources,debate_id')
            .order('edition', ascending: false)
            .limit(1),
      _ => throw ArgumentError.value(tab),
    };
    final result = await request.timeout(const Duration(seconds: 15));
    return (result as List).cast<Json>();
  }

  Future<void> refresh() async {
    final request = load(index);
    setState(() => feed = request);
    try {
      await request;
    } catch (_) {
      // The FutureBuilder presents the retry action.
    }
  }

  Future<List<Json>> loadPreview(int tab) {
    final request = load(tab);
    // The preview may be below the fold when its request fails.
    unawaited(request.then<void>((_) {}, onError: (Object _, StackTrace _) {}));
    return request;
  }

  Future<void> refreshHome() async {
    setState(() {
      homeBulletin = load(3);
      homeDebates = load(1);
      homePolls = load(2);
    });
    try {
      await Future.wait([homeBulletin, homeDebates, homePolls]);
    } catch (_) {
      // Each preview renders its own error and retry action.
    }
  }

  void select(int tab) {
    if (tab == index) return;
    setState(() {
      index = tab;
      if (tab == 1 || tab == 2) feed = load(tab);
    });
  }

  Future<void> open(Json row, int tab) async {
    final previous = index;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => tab == 1
            ? LiveDebate(client: client, row: row)
            : LivePoll(client: client, row: row),
      ),
    );
    if (!mounted || previous != index) return;
    if (previous == 0) {
      await refreshHome();
    } else {
      await refresh();
    }
  }

  void openAlerts() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => LiveAlerts(load: () => load(0), client: client),
    ),
  );

  Future<void> create([int? tab]) async {
    final previous = index;
    final debate = (tab ?? previous) == 1;
    List<String>? values = debate
        ? ['', '', 'Éducation', 'non']
        : ['', 'Communauté', ''];
    String? problem;
    do {
      // Reopen the form with what was typed until it passes the checks.
      values = await liveForm(
        context,
        problem ?? (debate ? 'Créer un débat' : 'Créer un sondage'),
        debate
            ? ['Titre', 'Description', 'Catégorie', 'Anonyme ? oui / non']
            : ['Question', 'Catégorie', 'Choix (un par ligne, 2 à 6)'],
        initial: values!,
      );
      if (values == null || !mounted) return;
      problem = debate ? debateProblem(values) : pollProblem(values);
    } while (problem != null);
    try {
      if (debate) {
        await client
            .rpc(
              'save_debate',
              params: {
                'title_arg': values[0],
                'body_arg': values[1],
                'category_arg': values[2],
                'anonymous_arg': values[3].toLowerCase() == 'oui',
              },
            )
            .timeout(const Duration(seconds: 12));
      } else {
        await client
            .rpc(
              'create_poll',
              params: {
                'question_arg': values[0],
                'category_arg': values[1],
                'choices': pollChoices(values[2]),
              },
            )
            .timeout(const Duration(seconds: 12));
      }
      if (!mounted) return;
      message(context, 'Contribution publiée.');
      if (previous == index) {
        if (index == 0) {
          await refreshHome();
        } else {
          await refresh();
        }
      }
    } catch (error) {
      if (mounted) {
        message(context, switch (error) {
          PostgrestException(message: 'Community suspension') =>
            'La publication est suspendue temporairement pour ton compte.',
          _ when isRateLimited(error) =>
            'Trop de contributions d’un coup. Réessaie dans une minute.',
          _ => 'Enregistrement impossible. Vérifie ta connexion puis réessaie.',
        });
      }
    }
  }

  Widget discussion(Json row) => DiscussionCard(
    title: row['title'],
    category: row['category'],
    byline: '${row['comment_count']} commentaire(s) · ${row['author_name']}',
    onTap: () => open(row, 1),
  );

  Widget listState(
    Future<List<Json>>? future,
    Future<void> Function() retry,
    Widget Function(List<Json>) content,
  ) => FutureBuilder<List<Json>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (snapshot.hasError) {
        return Panel(
          child: TextButton(
            onPressed: retry,
            child: const Text('Service indisponible · Réessayer'),
          ),
        );
      }
      return content(snapshot.data ?? []);
    },
  );

  Widget bulletin(Json row) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading('Journal du jour', 20),
        Text("${row['edition']} · Par TruthBot"),
        const SizedBox(height: 10),
        heading(row['title'], 18),
        const SizedBox(height: 6),
        Text(row['summary']),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Sources'),
          children: [
            for (final source in (row['sources'] as List).cast<Json>())
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text("${source['publisher']} · ${source['title']}"),
                subtitle: SelectableText(source['url']),
              ),
          ],
        ),
        TextButton(
          onPressed: () => select(1),
          child: const Text('Voir les débats'),
        ),
      ],
    ),
  );

  Widget home() => CommunityPage(
    title: 'TruthSpeaks',
    brand: true,
    refresh: refreshHome,
    actions: [
      IconButton(
        tooltip: 'Profil',
        onPressed: () => select(4),
        icon: const Icon(Icons.account_circle_outlined),
      ),
    ],
    children: [
      HomeAlert(onTap: openAlerts),
      FutureBuilder<List<Json>>(
        future: homeBulletin,
        builder: (context, snapshot) {
          final rows = snapshot.data;
          return rows == null || rows.isEmpty
              ? const SizedBox.shrink()
              : bulletin(rows.first);
        },
      ),
      Padding(
        padding: const EdgeInsets.only(top: 9, bottom: 4),
        child: Row(
          children: [
            Expanded(child: heading('Débats')),
            TextButton(
              onPressed: () => select(1),
              child: const Text('Voir tout'),
            ),
          ],
        ),
      ),
      listState(
        homeDebates,
        refreshHome,
        (rows) => column([
          if (rows.isEmpty) emptyContributions(1),
          for (final row in rows.take(2)) discussion(row),
        ]),
      ),
      section('Sondages récents'),
      listState(
        homePolls,
        refreshHome,
        (rows) => column([
          if (rows.isEmpty) emptyContributions(2),
          for (final row in rows.take(1))
            Panel(
              onTap: () => open(row, 2),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const IconTile(Icons.bar_chart),
                title: heading(row['question'], 16),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
        ]),
      ),
    ],
  );

  Widget emptyContributions(int tab) {
    final debates = tab == 1;
    return Panel(
      child: column([
        heading(debates ? 'Aucun débat publié' : 'Aucun sondage publié', 16),
        const SizedBox(height: 5),
        const Text('Ta contribution sera visible dès sa publication.'),
        TextButton.icon(
          onPressed: () => create(tab),
          icon: const Icon(Icons.add),
          label: Text(debates ? 'Proposer un débat' : 'Proposer un sondage'),
        ),
      ]),
    );
  }

  Widget contributions(int tab) {
    final debates = tab == 1;
    return CommunityPage(
      title: debates ? 'Débats' : 'Sondages',
      refresh: refresh,
      fab: FloatingActionButton.extended(
        onPressed: create,
        label: Text(debates ? 'Créer un débat' : 'Créer un sondage'),
        icon: const Icon(Icons.add),
      ),
      children: [
        if (debates) ...[
          TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Rechercher un débat',
            ),
          ),
          const SizedBox(height: 12),
        ],
        listState(feed, refresh, (rows) {
          final query = search.text.trim().toLowerCase();
          final visible = !debates || query.isEmpty
              ? rows
              : rows
                    .where(
                      (row) =>
                          '${row['title']} ${row['body']} ${row['category']}'
                              .toLowerCase()
                              .contains(query),
                    )
                    .toList();
          return column([
            if (rows.isEmpty)
              emptyContributions(tab)
            else if (visible.isEmpty)
              const Panel(
                child: Text('Aucun débat ne correspond à ta recherche.'),
              ),
            for (final row in visible)
              if (debates)
                discussion(row)
              else
                livePollCard(row, onOpen: () => open(row, 2)),
          ]);
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: TruthNavigation(index: index, onSelected: select),
    body: IndexedStack(
      index: index,
      children: [
        if (index == 0) home() else const SizedBox.shrink(),
        if (index == 1) contributions(1) else const SizedBox.shrink(),
        if (index == 2) contributions(2) else const SizedBox.shrink(),
        Scaffold(
          appBar: AppBar(title: heading('TruthBot', 22)),
          body: LiveBot(client: client),
        ),
        CommunityPage(
          title: 'Profil',
          children: [LiveProfile(client: client, onSignOut: widget.onSignOut)],
        ),
      ],
    ),
  );
}

Widget livePollCard(
  Json row, {
  List<Json>? options,
  String? voted,
  VoidCallback? onOpen,
  ValueChanged<int>? onVote,
}) {
  final choices = options ?? (row['options'] as List? ?? const []).cast<Json>();
  final selected = voted ?? row['own_vote'];
  final selectedIndex = choices.indexWhere(
    (option) => option['id'] == selected,
  );
  final closes = DateTime.tryParse(row['closes_at'] as String? ?? '');
  return PollResultsCard(
    title: row['question'],
    category: row['category'],
    choices: [for (final option in choices) option['label'] as String],
    counts: [for (final option in choices) option['votes'] as int],
    closed: closes != null && !closes.isAfter(DateTime.now()),
    selected: selectedIndex < 0 ? null : selectedIndex,
    onOpen: onOpen,
    onVote: onVote,
  );
}

class LiveAlerts extends StatefulWidget {
  const LiveAlerts({super.key, required this.load, required this.client});
  final Future<List<Json>> Function() load;
  final SupabaseClient client;

  @override
  State<LiveAlerts> createState() => _LiveAlertsState();
}

class _LiveAlertsState extends State<LiveAlerts> {
  late Future<List<Json>> alerts = widget.load();
  String selected = 'Toutes';

  Future<void> refresh() async {
    final request = widget.load();
    setState(() => alerts = request);
    try {
      await request;
    } catch (_) {
      // The FutureBuilder renders the retry action.
    }
  }

  @override
  Widget build(BuildContext context) => CommunityPage(
    title: 'Alertes Info - Burundi',
    refresh: refresh,
    children: [
      Wrap(
        spacing: 6,
        children: [
          for (final label in [
            'Toutes',
            'À vérifier',
            'Fausses',
            'Confirmées',
            'Prudence',
          ])
            FilterChip(
              label: Text(label),
              selected: selected == label,
              onSelected: (_) => setState(() => selected = label),
            ),
        ],
      ),
      const SizedBox(height: 9),
      FutureBuilder<List<Json>>(
        future: alerts,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return Panel(
              child: TextButton(
                onPressed: refresh,
                child: const Text('Alertes indisponibles · Réessayer'),
              ),
            );
          }
          final rows = (snapshot.data ?? [])
              .where(
                (row) => selected == 'Toutes' || selected == alertStatus(row),
              )
              .toList();
          return column([
            if (rows.isEmpty)
              const Panel(child: Text('Aucune alerte disponible.')),
            for (final row in rows)
              Panel(
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => LiveAlert(client: widget.client, row: row),
                  ),
                ),
                child: column([
                  StatusTag(
                    alertStatus(row),
                    color: alertColor(row),
                    icon: Icons.info_outline,
                  ),
                  const SizedBox(height: 10),
                  heading(row['title'], 18),
                  const SizedBox(height: 5),
                  Text(
                    row['explanation'],
                    style: const TextStyle(color: muted, height: 1.4),
                  ),
                  if (row['fictional'] == true)
                    const Text(
                      'Exercice fictif',
                      style: TextStyle(color: muted),
                    ),
                ]),
              ),
          ]);
        },
      ),
    ],
  );
}

String alertStatus(Json row) => switch (row['verification']) {
  'confirmed' => 'Confirmées',
  'false' => 'Fausses',
  'caution' => 'Prudence',
  _ => 'À vérifier',
};

Color alertColor(Json row) => switch (row['verification']) {
  'confirmed' => const Color(0xff166534),
  'false' => const Color(0xffb91c1c),
  _ => const Color(0xff854d0e),
};

String? _length(String value, String field, int min, int max) {
  final length = value.trim().length;
  if (length < min) return '$field : au moins $min caractères.';
  if (length > max) return '$field : $max caractères au maximum.';
  return null;
}

/// Checks a new debate against the database's limits, so the participant
/// learns what to fix instead of getting a generic failure.
String? debateProblem(List<String> values) =>
    _length(values[0], 'Titre', 5, 200) ??
    _length(values[1], 'Description', 5, 1500) ??
    _length(values[2], 'Catégorie', 1, 60);

/// The choices of a new poll, one per line, without blank lines.
List<String> pollChoices(String lines) => [
  for (final line in lines.split('\n'))
    if (line.trim().isNotEmpty) line.trim(),
];

String? pollProblem(List<String> values) {
  final problem =
      _length(values[0], 'Question', 5, 240) ??
      _length(values[1], 'Catégorie', 1, 60);
  if (problem != null) return problem;
  final choices = pollChoices(values[2]);
  if (choices.length < 2 || choices.length > 6) {
    return 'Propose entre 2 et 6 choix, un par ligne.';
  }
  for (final choice in choices) {
    if (choice.length > 120) return 'Chaque choix : 120 caractères au maximum.';
  }
  return null;
}

bool isRateLimited(Object error) =>
    error is PostgrestException && error.message.contains('Rate limit');

void message(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<List<String>?> liveForm(
  BuildContext context,
  String title,
  List<String> labels, {
  List<String> initial = const [],
}) async {
  final controllers = [
    for (final (i, _) in labels.indexed)
      TextEditingController(text: i < initial.length ? initial[i] : ''),
  ];
  final result = await showDialog<List<String>>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, label) in labels.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: controllers[i],
                decoration: InputDecoration(labelText: label),
                obscureText: label.toLowerCase().contains('mot de passe'),
                keyboardType: label.startsWith('Code')
                    ? TextInputType.number
                    : label.contains('e-mail')
                    ? TextInputType.emailAddress
                    : null,
                maxLines: label == 'Description' || label.startsWith('Choix')
                    ? 4
                    : 1,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            controllers.map((field) => field.text.trim()).toList(),
          ),
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
  // Keep the controllers alive through the dialog's reverse animation.
  Timer(const Duration(milliseconds: 400), () {
    for (final field in controllers) {
      field.dispose();
    }
  });
  return result;
}

class LiveAlert extends StatefulWidget {
  const LiveAlert({super.key, required this.client, required this.row});
  final SupabaseClient client;
  final Json row;
  @override
  State<LiveAlert> createState() => _LiveAlertState();
}

class _LiveAlertState extends State<LiveAlert> {
  late final sources = widget.client
      .from('alert_sources')
      .select('title,url,publisher,accessed_at')
      .eq('alert_id', widget.row['id'])
      .limit(20)
      .timeout(const Duration(seconds: 12));
  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    return CommunityPage(
      title: 'Alerte',
      children: [
        Panel(
          child: column([
            StatusTag(
              alertStatus(row),
              color: alertColor(row),
              icon: Icons.info_outline,
            ),
            const SizedBox(height: 10),
            heading(row['title'], 22),
            if (row['fictional'] == true) const Text('Exercice fictif'),
          ]),
        ),
        ListTile(
          title: const Text('Affirmation'),
          subtitle: Text(row['claim']),
        ),
        ListTile(
          title: const Text('Explication'),
          subtitle: Text(row['explanation']),
        ),
        if (row['correction_note'] != null)
          ListTile(
            title: const Text('Correction'),
            subtitle: Text(row['correction_note']),
          ),
        FutureBuilder(
          future: sources,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Text('Sources indisponibles.');
            if (!snapshot.hasData) return const LinearProgressIndicator();
            return Column(
              children: [
                for (final source in snapshot.data!)
                  ListTile(
                    title: Text(source['title']),
                    subtitle: SelectableText(source['url']),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class LiveDebate extends StatefulWidget {
  const LiveDebate({super.key, required this.client, required this.row});
  final SupabaseClient client;
  final Json row;
  @override
  State<LiveDebate> createState() => _LiveDebateState();
}

class _LiveDebateState extends State<LiveDebate> {
  late bool liked = widget.row['liked'] == true;
  final comment = TextEditingController();
  late Future<dynamic> replies = load();
  bool sending = false;
  Future<dynamic> load() => widget.client
      .rpc('debate_comments', params: {'debate': widget.row['id']})
      .timeout(const Duration(seconds: 12));
  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final body = comment.text.trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await widget.client
          .rpc(
            'save_comment',
            params: {'debate': widget.row['id'], 'body_arg': body},
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      comment.clear();
      setState(() => replies = load());
      message(context, 'Commentaire publié.');
    } catch (error) {
      if (mounted) {
        message(
          context,
          error is PostgrestException && error.message == 'Community suspension'
              ? 'La publication est suspendue temporairement pour ton compte.'
              : 'Commentaire indisponible. Réessaie plus tard.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: heading('Débat', 22),
      actions: [
        IconButton(
          tooltip: 'Signaler',
          icon: const Icon(Icons.flag_outlined),
          onPressed: () =>
              liveReport(context, widget.client, 'debate', widget.row['id']),
        ),
        if (widget.row['blockable'] == true)
          IconButton(
            tooltip: 'Bloquer l’auteur',
            icon: const Icon(Icons.block),
            onPressed: () async {
              final navigator = Navigator.of(context);
              if (await liveBlock(
                context,
                widget.client,
                'debate',
                widget.row['id'],
              )) {
                navigator.pop();
              }
            },
          ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                note(widget.row['author_name']),
                Text(
                  widget.row['title'],
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(widget.row['body']),
                TextButton.icon(
                  onPressed: () async {
                    try {
                      final result = await widget.client
                          .rpc(
                            'set_debate_like',
                            params: {
                              'debate': widget.row['id'],
                              'liked': !liked,
                            },
                          )
                          .timeout(const Duration(seconds: 12));
                      if (mounted) setState(() => liked = result == true);
                    } catch (_) {
                      if (context.mounted) {
                        message(context, 'Réaction indisponible.');
                      }
                    }
                  },
                  icon: Icon(liked ? Icons.favorite : Icons.favorite_border),
                  label: const Text('J’aime'),
                ),
                FutureBuilder(
                  future: replies,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Text('Commentaires indisponibles.');
                    }
                    if (!snapshot.hasData) {
                      return const LinearProgressIndicator();
                    }
                    return Column(
                      children: [
                        for (final item in (snapshot.data as List))
                          Panel(
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: heading(item['author_name'], 15),
                              subtitle: Text(item['body']),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'Actions sur le commentaire',
                                onSelected: (action) async {
                                  if (action == 'report') {
                                    await liveReport(
                                      context,
                                      widget.client,
                                      'comment',
                                      item['id'],
                                    );
                                  } else if (await liveBlock(
                                        context,
                                        widget.client,
                                        'comment',
                                        item['id'],
                                      ) &&
                                      mounted) {
                                    setState(() => replies = load());
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'report',
                                    child: Text('Signaler'),
                                  ),
                                  if (item['blockable'] == true)
                                    const PopupMenuItem(
                                      value: 'block',
                                      child: Text('Bloquer l’auteur'),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: comment,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'Écris un commentaire…',
                      counterText: '',
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Envoyer',
                  onPressed: sending ? null : send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Blocks the author of a named debate or comment. Anonymous contributions
/// cannot be blocked: the server refuses, so that a block never reveals who
/// wrote them. Returns whether the author is now blocked.
Future<bool> liveBlock(
  BuildContext context,
  SupabaseClient client,
  String kind,
  String id,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Bloquer l’auteur ?'),
      content: const Text(
        'Tu ne verras plus ses contributions publiées sous son nom, et il ne '
        'verra plus les tiennes. Tu peux le débloquer depuis ton profil.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Bloquer'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    final blocked = await client
        .rpc('block_author', params: {'kind': kind, 'target': id})
        .timeout(const Duration(seconds: 12));
    if (context.mounted) {
      message(
        context,
        blocked == true ? 'Auteur bloqué.' : 'Blocage indisponible.',
      );
    }
    return blocked == true;
  } catch (_) {
    if (context.mounted) message(context, 'Blocage indisponible.');
    return false;
  }
}

Future<void> liveReport(
  BuildContext context,
  SupabaseClient client,
  String kind,
  String id,
) async {
  final fields = await liveForm(context, 'Signaler ce contenu', ['Motif']);
  if (fields == null || fields.single.isEmpty || !context.mounted) return;
  try {
    final accepted = await client
        .rpc(
          'report_content',
          params: {'kind': kind, 'target': id, 'reason_arg': fields.single},
        )
        .timeout(const Duration(seconds: 12));
    if (context.mounted) {
      message(
        context,
        accepted == true
            ? 'Signalement envoyé.'
            : 'Ce signalement est indisponible ou déjà en attente.',
      );
    }
  } catch (_) {
    if (context.mounted) message(context, 'Signalement indisponible.');
  }
}

class LivePoll extends StatefulWidget {
  const LivePoll({super.key, required this.client, required this.row});
  final SupabaseClient client;
  final Json row;
  @override
  State<LivePoll> createState() => _LivePollState();
}

class _LivePollState extends State<LivePoll> {
  late final options = (widget.row['options'] as List? ?? [])
      .map((option) => Json.of(option as Json))
      .toList();
  late String? voted = widget.row['own_vote'];
  bool busy = false;

  Future<void> vote(Json option) async {
    setState(() => busy = true);
    try {
      final accepted = await widget.client
          .rpc(
            'vote_poll',
            params: {'poll': widget.row['id'], 'choice': option['id']},
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      if (accepted == true) {
        setState(() {
          voted = option['id'];
          option['votes'] = (option['votes'] as int) + 1;
        });
      } else {
        message(context, 'Vote indisponible ou déjà enregistré.');
      }
    } catch (_) {
      if (mounted) message(context, 'Vote indisponible. Réessaie plus tard.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final closes = DateTime.tryParse(widget.row['closes_at'] as String? ?? '');
    final closed = closes != null && !closes.isAfter(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sondage'),
        actions: [
          IconButton(
            tooltip: 'Signaler le sondage',
            onPressed: () =>
                liveReport(context, widget.client, 'poll', widget.row['id']),
            icon: const Icon(Icons.flag_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        children: [
          livePollCard(
            widget.row,
            options: options,
            voted: voted,
            onVote: busy || voted != null || closed
                ? null
                : (index) => vote(options[index]),
          ),
        ],
      ),
    );
  }
}

class LiveBot extends StatefulWidget {
  const LiveBot({super.key, required this.client});
  final SupabaseClient client;
  @override
  State<LiveBot> createState() => _LiveBotState();
}

class _LiveBotState extends State<LiveBot> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final List<Json> turns = [];

  void toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.jumpTo(scroll.position.maxScrollExtent);
    }
  });
  bool busy = false;
  String? failure;
  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> send({bool retry = false}) async {
    final text = input.text.trim();
    if ((!retry && text.isEmpty) || busy) return;
    setState(() {
      busy = true;
      failure = null;
      if (!retry) turns.add({'role': 'user', 'content': text});
    });
    if (!retry) input.clear();
    toBottom();
    try {
      final history = [
        for (final turn in turns) {...turn, 'answer': turn['content']},
      ];
      final reply = await askSupabaseTruthBot(history);
      if (mounted) {
        setState(
          () => turns.add({
            'role': 'assistant',
            'content': reply['answer'],
            'steps': reply['steps'],
            'safety_note': reply['safety_note'],
            'signature': reply['signature'],
            'turn_context': reply['turn_context'],
            'context_signature': reply['context_signature'],
          }),
        );
      }
    } catch (error) {
      final status = switch (error) {
        FunctionException(:final status) => status,
        _ => null,
      };
      if (mounted) {
        setState(
          () => failure = status == 429
              ? 'Limite atteinte. Patiente une minute.'
              : 'TruthBot est temporairement indisponible.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        toBottom();
      }
    }
  }

  Future<Json> askSupabaseTruthBot(List<Json> history) async {
    final response = await widget.client.functions
        .invoke('truthbot', body: {'messages': truthBotHistory(history)})
        .timeout(const Duration(seconds: 27));
    return truthBotReply(response.data as Json);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        const TruthBotBanner(
          subtitle: 'Réponses IA · Aucune recherche de preuves connectée.',
        ),
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(16),
            children: [
              const TruthBotMessage(
                text:
                    'Bonjour ! Partage une affirmation ou demande comment vérifier un message.',
              ),
              if (turns.isEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final prompt in [
                      'Comment vérifier une photo ?',
                      'Comment repérer un SMS frauduleux ?',
                    ])
                      ActionChip(
                        label: Text(prompt),
                        onPressed: () => input.text = prompt,
                      ),
                  ],
                ),
              for (final turn in turns)
                TruthBotMessage(
                  text: turn['content'],
                  fromUser: turn['role'] == 'user',
                  steps: (turn['steps'] as List? ?? const [])
                      .whereType<String>()
                      .toList(),
                  safetyNote: turn['safety_note'],
                ),
              if (busy) const LinearProgressIndicator(),
              if (failure != null)
                TextButton(
                  onPressed: () => send(retry: true),
                  child: Text('$failure Réessayer'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: input,
                  maxLength: 360,
                  decoration: const InputDecoration(
                    hintText: 'Écris ton message…',
                    counterText: '',
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Envoyer à TruthBot',
                onPressed: busy ? null : send,
                icon: const Icon(Icons.arrow_upward),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class LiveProfile extends StatefulWidget {
  const LiveProfile({super.key, required this.client, required this.onSignOut});
  final SupabaseClient client;
  final Future<void> Function() onSignOut;
  @override
  State<LiveProfile> createState() => _LiveProfileState();
}

class _LiveProfileState extends State<LiveProfile> {
  SupabaseClient get client => widget.client;
  Future<void> Function() get onSignOut => widget.onSignOut;
  late Future<String?> displayName = loadName();

  Future<String?> loadName() async {
    final row = await client
        .from('profiles')
        .select('display_name')
        .eq('user_id', client.auth.currentUser!.id)
        .maybeSingle()
        .timeout(const Duration(seconds: 12));
    return row?['display_name'] as String?;
  }

  @override
  Widget build(BuildContext context) => column([
    FutureBuilder<String?>(
      future: displayName,
      builder: (context, snapshot) => Panel(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const IconTile(Icons.person_outline, size: 53),
          title: heading(snapshot.data ?? 'Compte en ligne', 19),
          subtitle: Text(client.auth.currentUser?.email ?? ''),
        ),
      ),
    ),
    OutlinedButton(
      onPressed: () async {
        final current = await displayName.catchError((Object _) => null);
        if (!context.mounted) return;
        final fields = await liveForm(
          context,
          'Modifier le profil',
          ['Nom d’affichage'],
          initial: [?current],
        );
        if (fields == null || !context.mounted) return;
        try {
          await client
              .from('profiles')
              .upsert({
                'user_id': client.auth.currentUser!.id,
                'display_name': fields.single,
              })
              .timeout(const Duration(seconds: 12));
          if (!context.mounted) return;
          message(context, 'Profil enregistré.');
          setState(() => displayName = loadName());
        } on PostgrestException catch (error) {
          if (context.mounted) {
            message(
              context,
              error.code == '23514'
                  ? 'Choisis un nom de 1 à 50 caractères, autre que « Anonyme » ou « Participant ».'
                  : 'Profil indisponible.',
            );
          }
        } catch (_) {
          if (context.mounted) message(context, 'Profil indisponible.');
        }
      },
      child: const Text('Modifier le nom'),
    ),
    section('Paramètres'),
    ListTile(
      leading: const Icon(Icons.block),
      title: const Text('Comptes bloqués'),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => LiveBlocked(client: client)),
      ),
    ),
    ListTile(
      leading: const Icon(Icons.fact_check_outlined),
      title: const Text('Espace de révision'),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => LiveReview(client: client)),
      ),
    ),
    OutlinedButton(
      onPressed: () async {
        try {
          await onSignOut().timeout(const Duration(seconds: 12));
        } catch (_) {
          if (context.mounted) {
            message(context, 'Déconnexion indisponible. Réessaie.');
          }
        }
      },
      child: const Text('Se déconnecter'),
    ),
    TextButton(
      onPressed: () async {
        final fields = await liveForm(
          context,
          'Supprimer définitivement ton compte ?',
          ['Saisis SUPPRIMER pour confirmer'],
        );
        if (fields?.single != 'SUPPRIMER' || !context.mounted) return;
        try {
          await client.functions
              .invoke(
                'delete-account',
                headers: {'x-truthspeaks-confirmation': 'delete-my-account'},
              )
              .timeout(const Duration(seconds: 15));
          await onSignOut();
        } on FunctionException catch (error) {
          if (context.mounted) {
            message(
              context,
              error.status == 403
                  ? 'Par sécurité, déconnecte-toi, reconnecte-toi, puis réessaie dans les cinq minutes.'
                  : 'Suppression indisponible.',
            );
          }
        } catch (_) {
          if (context.mounted) {
            message(context, 'La suppression n’a pas pu être confirmée.');
          }
        }
      },
      child: const Text('Supprimer mon compte'),
    ),
  ]);
}

class LiveReview extends StatefulWidget {
  const LiveReview({super.key, required this.client});
  final SupabaseClient client;
  @override
  State<LiveReview> createState() => _LiveReviewState();
}

class _LiveReviewState extends State<LiveReview> {
  late Future<List<dynamic>> queue = load();
  bool submitting = false;

  Future<List<dynamic>> load() async =>
      await widget.client
              .rpc('pending_reviews')
              .timeout(const Duration(seconds: 12))
          as List;

  Future<void> decide(Json candidate, String decision) async {
    if (submitting) return;
    final suspend = decision == 'suspend';
    final response = await liveForm(
      context,
      suspend ? 'Suspendre pendant 24 h' : 'Décision de révision',
      ['Justification'],
    );
    if (response == null || response.single.isEmpty || !mounted || submitting) {
      return;
    }
    setState(() => submitting = true);
    try {
      final saved = await widget.client
          .rpc(
            suspend ? 'suspend_reported_contributor' : 'review_content',
            params: {
              'kind': candidate['kind'],
              'target': candidate['id'],
              if (!suspend) 'decision': decision,
              'rationale_arg': response.single,
            },
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      message(
        context,
        saved == true ? 'Décision enregistrée.' : 'Décision indisponible.',
      );
      setState(() => queue = load());
    } catch (_) {
      if (mounted) message(context, 'Décision indisponible.');
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Espace de révision')),
    body: FutureBuilder<List<dynamic>>(
      future: queue,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          return Center(
            child: TextButton(
              onPressed: () => setState(() => queue = load()),
              child: Text(
                error is PostgrestException && error.code == '42501'
                    ? 'Compte sans rôle de modération.'
                    : 'File de révision indisponible · Réessayer',
              ),
            ),
          );
        }
        final candidates = (snapshot.data ?? []).cast<Json>();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (candidates.isEmpty)
              const ListTile(title: Text('Aucun contenu en attente.')),
            for (final candidate in candidates)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(candidate['content']),
                      if ((candidate['reporter_count'] as num? ?? 0) > 0)
                        Text(
                          "${candidate['reporter_count']} compte(s) ont signalé cet auteur",
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          if ((candidate['reporter_count'] as num? ?? 0) >= 3)
                            TextButton(
                              onPressed: submitting
                                  ? null
                                  : () => decide(candidate, 'suspend'),
                              child: const Text('Suspendre 24 h'),
                            ),
                          TextButton(
                            onPressed: submitting
                                ? null
                                : () => decide(candidate, 'rejected'),
                            child: const Text('Masquer'),
                          ),
                          TextButton(
                            onPressed: submitting
                                ? null
                                : () => decide(candidate, 'published'),
                            child: const Text('Publier'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class LiveBlocked extends StatefulWidget {
  const LiveBlocked({super.key, required this.client});
  final SupabaseClient client;
  @override
  State<LiveBlocked> createState() => _LiveBlockedState();
}

class _LiveBlockedState extends State<LiveBlocked> {
  late Future<List<Json>> accounts = load();
  bool busy = false;

  Future<List<Json>> load() async =>
      ((await widget.client
                  .rpc('blocked_accounts')
                  .timeout(const Duration(seconds: 12)))
              as List)
          .cast<Json>();

  Future<void> unblock(Json account) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.client
          .rpc('unblock_account', params: {'account': account['account']})
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      message(context, '${account['display_name']} est débloqué.');
      setState(() => accounts = load());
    } catch (_) {
      if (mounted) message(context, 'Déblocage indisponible.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Comptes bloqués')),
    body: FutureBuilder<List<Json>>(
      future: accounts,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => accounts = load()),
              child: const Text('Liste indisponible · Réessayer'),
            ),
          );
        }
        final rows = snapshot.data ?? [];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (rows.isEmpty)
              const ListTile(title: Text('Aucun compte bloqué.')),
            for (final account in rows)
              ListTile(
                leading: const Icon(Icons.person_off_outlined),
                title: Text(account['display_name'] as String),
                trailing: TextButton(
                  onPressed: busy ? null : () => unblock(account),
                  child: const Text('Débloquer'),
                ),
              ),
          ],
        );
      },
    ),
  );
}
