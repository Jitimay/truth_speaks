// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase/supabase.dart';

import 'design.dart' show NavigationIcon;
import 'live_auth.dart';
import 'truthbot_client.dart' show truthBotHistory, truthBotReply;
import 'truthbot_message.dart';

const liveUrl = String.fromEnvironment('SUPABASE_URL');
const liveKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
bool get liveConfigured =>
    Uri.tryParse(liveUrl)?.scheme == 'https' && liveKey.isNotEmpty;

typedef Json = Map<String, dynamic>;

class LivePage extends StatefulWidget {
  const LivePage({super.key, this.sessionStore = const SecureSessionStore()});
  final SessionStore sessionStore;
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
    unawaited(restore());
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

  @override
  Widget build(BuildContext context) {
    if (restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (client.auth.currentSession != null) {
      return LiveCommunity(client: client, onSignOut: signOut);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('TruthSpeaks en ligne')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Connecte-toi pour participer aux débats et aux sondages.',
          ),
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
            child: const Text('Se connecter'),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => authenticate(signUp: true),
            child: const Text('Créer un compte'),
          ),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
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
  static const sections = [
    'Alertes',
    'Débats',
    'Sondages',
    'TruthBot',
    'Profil',
  ];
  static const icons = [
    NavigationIcon.alerts,
    NavigationIcon.debates,
    NavigationIcon.polls,
    NavigationIcon.bot,
    NavigationIcon.profile,
  ];
  int index = 0;
  late Future<List<Json>> feed = load(0);
  SupabaseClient get client => widget.client;

  Future<List<Json>> load(int tab) async {
    final Future<dynamic> request = switch (tab) {
      0 =>
        client
            .from('alerts')
            .select(
              'id,title,claim,explanation,verification,published_at,verified_at,correction_note,fictional',
            )
            .order('published_at')
            .limit(30),
      1 => client.rpc('debate_feed', params: {'page_size': 30}),
      2 => client.rpc('poll_feed', params: {'page_size': 30}),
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

  void select(int tab) {
    if (tab == index) return;
    setState(() {
      index = tab;
      if (tab < 3) feed = load(tab);
    });
  }

  Future<void> open(Json row) async {
    final selected = index;
    if (selected == 0) {
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => LiveAlert(client: client, row: row),
      );
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => selected == 1
              ? LiveDebate(client: client, row: row)
              : LivePoll(client: client, row: row),
        ),
      );
      if (mounted && selected == index) await refresh();
    }
  }

  Future<void> create() async {
    final selected = index;
    final debate = selected == 1;
    final values = await liveForm(
      context,
      debate ? 'Créer un débat' : 'Créer un sondage',
      debate
          ? ['Titre', 'Description', 'Catégorie', 'Anonyme ? oui / non']
          : ['Question', 'Catégorie', 'Choix (un par ligne, 2 à 6)'],
      initial: debate ? ['', '', 'Éducation', 'non'] : ['', 'Communauté'],
    );
    if (values == null || !mounted) return;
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
                'choices': values[2]
                    .split('\n')
                    .map((choice) => choice.trim())
                    .where((choice) => choice.isNotEmpty)
                    .toList(),
              },
            )
            .timeout(const Duration(seconds: 12));
      }
      if (!mounted) return;
      message(context, 'Contribution envoyée en révision.');
      if (selected == index) await refresh();
    } catch (_) {
      if (mounted) {
        message(
          context,
          'Enregistrement impossible. Vérifie les champs ou réessaie.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(sections[index])),
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: select,
      destinations: [
        for (var tab = 0; tab < sections.length; tab++)
          icons[tab].destination(sections[tab]),
      ],
    ),
    floatingActionButton: index == 1 || index == 2
        ? FloatingActionButton.extended(
            onPressed: create,
            label: Text(index == 1 ? 'Créer un débat' : 'Créer un sondage'),
            icon: const Icon(Icons.add),
          )
        : null,
    body: IndexedStack(
      index: index < 3 ? 0 : index - 2,
      children: [
        if (index < 3)
          FutureBuilder<List<Json>>(
            future: feed,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: refresh,
                    child: const Text('Service indisponible · Réessayer'),
                  ),
                );
              }
              final rows = snapshot.data ?? [];
              return RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                  children: [
                    if (rows.isEmpty)
                      const ListTile(title: Text('Aucun contenu disponible.')),
                    for (final row in rows)
                      Card(
                        child: ListTile(
                          title: Text(
                            (row['title'] ?? row['question']) as String,
                          ),
                          subtitle: Text(
                            index == 0
                                ? (row['fictional'] == true
                                      ? 'Exercice fictif'
                                      : 'Alerte publiée')
                                : index == 1
                                ? '${row['category']} · ${row['comment_count']} commentaire(s)'
                                : row['category'] as String,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => open(row),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        if (index >= 3) const SizedBox.shrink(),
        LiveBot(client: client),
        LiveProfile(client: client, onSignOut: widget.onSignOut),
      ],
    ),
  );
}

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
    final state = switch (row['verification']) {
      'confirmed' => 'Confirmée',
      'false' => 'Fausse',
      'caution' => 'Prudence',
      _ => 'À vérifier',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      shrinkWrap: true,
      children: [
        Text(row['title'], style: Theme.of(context).textTheme.titleLarge),
        Text(row['fictional'] == true ? 'Exercice fictif · $state' : state),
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
      message(context, 'Commentaire envoyé en révision.');
    } catch (_) {
      if (mounted) {
        message(context, 'Commentaire indisponible. Réessaie plus tard.');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Débat'),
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
                Text(widget.row['author_name']),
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
                          ListTile(
                            title: Text(item['author_name']),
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
    final total = options.fold(
      0,
      (sum, option) => sum + (option['votes'] as int),
    );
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
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.row['question'],
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            closed
                ? 'Clos'
                : voted == null
                ? 'Sélectionne une réponse pour voter.'
                : 'Tu as voté.',
          ),
          for (final option in options)
            Card(
              child: ListTile(
                title: Text(option['label']),
                leading: Icon(
                  voted == option['id']
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                ),
                trailing: Text(
                  '${total == 0 ? 0 : (100 * (option['votes'] as int) / total).round()} %',
                ),
                onTap: busy || voted != null || closed
                    ? null
                    : () => vote(option),
              ),
            ),
          Text('$total vote(s)'),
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
      final response = await widget.client.functions
          .invoke(
            'truthbot',
            body: {
              'messages': truthBotHistory([
                for (final turn in turns) {...turn, 'answer': turn['content']},
              ]),
            },
          )
          .timeout(const Duration(seconds: 27));
      final reply = truthBotReply(response.data as Json);
      if (mounted) {
        setState(
          () => turns.add({
            'role': 'assistant',
            'content': reply['answer'],
            'status': reply['state'],
            'steps': reply['steps'],
            'safety_note': reply['safety_note'],
            'signature': reply['signature'],
          }),
        );
      }
    } on FunctionException catch (error) {
      if (mounted) {
        setState(
          () => failure = error.status == 429
              ? 'Limite atteinte. Patiente une minute.'
              : 'TruthBot est temporairement indisponible.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => failure = 'TruthBot est temporairement indisponible.');
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        toBottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        const ListTile(
          leading: Icon(Icons.smart_toy_outlined),
          title: Text('Ton Assistant Anti-Désinformation'),
          subtitle: Text(
            'Réponses IA · Aucune recherche de preuves connectée.',
          ),
        ),
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(16),
            children: [
              for (final turn in turns)
                TruthBotMessage(
                  text: turn['content'],
                  fromUser: turn['role'] == 'user',
                  status: turn['status'],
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

class LiveProfile extends StatelessWidget {
  const LiveProfile({super.key, required this.client, required this.onSignOut});
  final SupabaseClient client;
  final Future<void> Function() onSignOut;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      ListTile(
        leading: const Icon(Icons.person_outline),
        title: const Text('Compte en ligne'),
        subtitle: Text(client.auth.currentUser?.email ?? ''),
      ),
      OutlinedButton(
        onPressed: () async {
          final fields = await liveForm(context, 'Modifier le profil', [
            'Nom d’affichage',
          ]);
          if (fields == null || !context.mounted) return;
          try {
            await client
                .from('profiles')
                .upsert({
                  'user_id': client.auth.currentUser!.id,
                  'display_name': fields.single,
                })
                .timeout(const Duration(seconds: 12));
            if (context.mounted) message(context, 'Profil enregistré.');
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
    ],
  );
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
    final response = await liveForm(context, 'Décision de révision', [
      'Justification',
    ]);
    if (response == null || response.single.isEmpty || !mounted || submitting) {
      return;
    }
    setState(() => submitting = true);
    try {
      final saved = await widget.client
          .rpc(
            'review_content',
            params: {
              'kind': candidate['kind'],
              'target': candidate['id'],
              'decision': decision,
              'rationale_arg': response.single,
            },
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      message(
        context,
        saved == true ? 'Décision enregistrée.' : 'Contenu indisponible.',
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
                      Wrap(
                        spacing: 8,
                        children: [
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
