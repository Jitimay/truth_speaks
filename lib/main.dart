// Flutter stable channel compatibility for the Material 3 SDK import.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo.dart';
import 'design.dart';
import 'l10n/app_localizations.dart';
import 'live.dart';
import 'truthbot_client.dart';
import 'truthbot_message.dart';

const categories = ['Éducation', 'Dialogue', 'Communauté'];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Splash()));
  final preferences = await SharedPreferences.getInstance();
  runApp(TruthSpeaks(repository: PreferencesRepository(preferences)));
}

class Splash extends StatelessWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: navy,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandLogo(size: 88),
          SizedBox(height: 20),
          Text(
            'TruthSpeaks',
            style: TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'Vérifie. Pense. Construis la Paix.',
            style: TextStyle(color: Colors.white),
          ),
          Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ],
      ),
    ),
  );
}

class TruthSpeaks extends StatefulWidget {
  const TruthSpeaks({super.key, required this.repository});
  final DemoRepository repository;
  @override
  State<TruthSpeaks> createState() => _TruthSpeaksState();
}

class _TruthSpeaksState extends State<TruthSpeaks> {
  late final demo = DemoCubit(widget.repository);
  final messenger = GlobalKey<ScaffoldMessengerState>();
  late final errors = demo.errors.stream.listen((_) {
    messenger.currentState?.showSnackBar(
      const SnackBar(
        content: Text(
          'Impossible d’enregistrer les changements sur cet appareil.',
        ),
      ),
    );
  });
  late final router = GoRouter(
    initialLocation: demo.state['entered'] == true ? '/' : '/bienvenue',
    routes: [
      GoRoute(path: '/bienvenue', builder: (_, _) => const Welcome()),
      if (liveConfigured)
        GoRoute(path: '/en-ligne', builder: (_, _) => const LivePage()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => Tabs(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const Home(),
                routes: [
                  GoRoute(
                    path: 'alertes',
                    builder: (_, _) => const AlertsPage(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        builder: (_, state) => AlertDetail(
                          index:
                              int.tryParse(state.pathParameters['id'] ?? '') ??
                              -1,
                        ),
                      ),
                    ],
                  ),
                  GoRoute(path: 'defi', builder: (_, _) => const Challenge()),
                  GoRoute(
                    path: 'notifications',
                    builder: (_, _) => const Notifications(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/debats',
                builder: (_, _) => const Debates(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, state) =>
                        DebateDetail(id: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sondages',
                builder: (_, _) => const Polls(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (_, state) =>
                        PollDetail(id: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/truthbot', builder: (_, _) => const Chat()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profil',
                builder: (_, _) => const Profile(),
                routes: [
                  GoRoute(path: 'revision', builder: (_, _) => const Review()),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    redirect: (_, state) {
      if (demo.state['entered'] != true &&
          state.uri.path != '/bienvenue' &&
          state.uri.path != '/en-ligne') {
        return '/bienvenue';
      }
      return null;
    },
  );

  @override
  void initState() {
    super.initState();
    errors;
  }

  @override
  void dispose() {
    router.dispose();
    unawaited(errors.cancel());
    unawaited(demo.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: demo,
    child: MaterialApp.router(
      title: 'TruthSpeaks',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      routerConfig: router,
      theme: truthTheme(),
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  );
}

extension DemoContext on BuildContext {
  DemoCubit get demo => read<DemoCubit>();
  Record get snapshot => watch<DemoCubit>().state;
  AppLocalizations get strings => AppLocalizations.of(this)!;
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: navy,
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [navy, Color(0xff1a397d)],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandLogo(size: 88),
                  const SizedBox(height: 20),
                  const Text(
                    'TruthSpeaks',
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    context.strings.slogan,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, color: Colors.white),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: blue,
                      ),
                      onPressed: () {
                        context.demo.update((next) => next['entered'] = true);
                        context.go('/');
                      },
                      child: Text(context.strings.enter),
                    ),
                  ),
                  if (liveConfigured)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => context.push('/en-ligne'),
                      child: const Text('Se connecter en ligne'),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Français · Sans compte\nLes données de la démo sont stockées sur cet appareil.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xffdbe6ff), height: 1.45),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class Tabs extends StatelessWidget {
  const Tabs({super.key, required this.shell});
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: shell,
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line)),
      ),
      child: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
        destinations: [
          NavigationIcon.home.destination(context.strings.home),
          NavigationIcon.debates.destination(context.strings.debates),
          NavigationIcon.polls.destination(context.strings.polls),
          NavigationIcon.bot.destination(context.strings.bot),
          NavigationIcon.profile.destination(context.strings.profile),
        ],
      ),
    ),
  );
}

class Page extends StatelessWidget {
  const Page({
    super.key,
    required this.title,
    required this.children,
    this.actions,
    this.fab,
    this.brand = false,
    this.refresh,
  });
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? fab;
  final bool brand;
  final Future<void> Function()? refresh;
  @override
  Widget build(BuildContext context) {
    final list = ListView(
      key: PageStorageKey(title),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(18, 10, 18, fab == null ? 24 : 88),
      children: children,
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: brand ? 73 : 64,
        titleSpacing: brand ? 18 : null,
        title: brand
            ? Row(
                children: [
                  const BrandLogo(size: 39),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        heading(title, 23),
                        Text(
                          context.strings.slogan,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xff526074),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : heading(title, 22),
        actions: actions,
      ),
      body: SafeArea(
        top: false,
        child: refresh == null
            ? list
            : RefreshIndicator(onRefresh: refresh!, child: list),
      ),
      floatingActionButton: fab,
    );
  }
}

Widget heading(String label, [double size = 20]) => Text(
  label,
  style: TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w800,
    color: ink,
    height: 1.2,
    letterSpacing: -.35,
  ),
);
Widget note(String label, {Color color = blue}) => Text(
  label,
  style: TextStyle(color: color, fontWeight: FontWeight.w600),
);
Widget section(String label) => Padding(
  padding: const EdgeInsets.only(top: 21, bottom: 11),
  child: heading(label),
);

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.color = Colors.white,
    this.border = line,
  });
  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final Color border;
  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: border),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(15), child: child),
        ),
      ),
    );
  }
}

Widget column(List<Widget> children) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.snapshot;
    final unread =
        data['notifications'] == true &&
        (data['read'] as List).length < notificationItems.length;
    return Page(
      title: 'TruthSpeaks',
      brand: true,
      refresh: () async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      },
      actions: [
        IconButton(
          tooltip: 'Notifications',
          icon: Badge(
            isLabelVisible: unread,
            child: const Icon(Icons.notifications_outlined),
          ),
          onPressed: () => context.push('/notifications'),
        ),
        IconButton(
          tooltip: 'Profil',
          icon: const Icon(Icons.account_circle_outlined),
          onPressed: () => context.go('/profil'),
        ),
      ],
      children: [
        DemoLabel(context.strings.demo),
        const HomeAlert(),
        section('Ton Impact'),
        Row(
          children: [
            Expanded(
              child: stat(
                Icons.check_circle_outline,
                Colors.green.shade800,
                data['completed'] == true ? '1' : '0',
                'Exercices vérifiés',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: stat(
                Icons.local_fire_department_outlined,
                Colors.brown.shade700,
                '${context.demo.streak}',
                'Jours de suite',
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 4),
          child: Row(
            children: [
              Expanded(child: heading('Débats Tendances')),
              TextButton(
                onPressed: () => context.go('/debats'),
                child: const Text('Voir tout'),
              ),
            ],
          ),
        ),
        for (final debate in visibleDebates(context).take(2))
          DebateTile(row: debate),
        if (visibleDebates(context).isEmpty)
          const Panel(child: Text('Aucun débat disponible.')),
        section('Sondages récents'),
        for (final poll
            in context.demo.rows('polls').where(pollAvailable).take(1))
          Panel(
            onTap: () => context.go('/sondages/${poll['id']}'),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bar_chart, color: blue),
              title: heading(poll['title'], 16),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
        section('Défi du jour'),
        Panel(
          onTap: () => context.go('/defi'),
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.psychology_outlined, color: blue),
            title: Text('Vrai ou faux ? Comment vérifier ?'),
            trailing: Icon(Icons.chevron_right),
          ),
        ),
      ],
    );
  }
}

class HomeAlert extends StatelessWidget {
  const HomeAlert({super.key});

  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    color: navy,
    child: Ink(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [navy, Color(0xff1b398b)],
        ),
      ),
      child: InkWell(
        onTap: () => context.go('/alertes'),
        child: Stack(
          children: [
            const Positioned(right: -27, top: -3, child: VerificationArtwork()),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 17, 18, 17),
              child: column([
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 7, color: accent),
                    SizedBox(width: 7),
                    Text(
                      'VÉRIFICATION',
                      style: TextStyle(
                        color: accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.25,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                const FractionallySizedBox(
                  widthFactor: .76,
                  child: Text(
                    'Alertes Info - Burundi',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      height: 1.08,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.55,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const FractionallySizedBox(
                  widthFactor: .76,
                  child: Text(
                    'Examine une affirmation et ses sources.',
                    style: TextStyle(
                      color: Color(0xffe0e9ff),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 13),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Consulter les alertes',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward, color: accent, size: 17),
                  ],
                ),
              ]),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget stat(IconData icon, Color color, String value, String label) => Panel(
  child: column([
    IconTile(icon, color: color, size: 35),
    const SizedBox(height: 8),
    heading(value, 28),
    const SizedBox(height: 3),
    Text(
      label,
      style: const TextStyle(
        color: muted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  ]),
);

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .22),
    child: Image.asset(
      'assets/truthspeaks_logo.png',
      width: size,
      height: size,
    ),
  );
}

Color statusColor(String status) => switch (status) {
  'Fausses' => const Color(0xffb91c1c),
  'Confirmées' => const Color(0xff166534),
  _ => const Color(0xff854d0e),
};

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key});
  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  String filter = 'Toutes';
  static const filters = [
    'Toutes',
    'À vérifier',
    'Fausses',
    'Confirmées',
    'Prudence',
  ];
  @override
  Widget build(BuildContext context) => Page(
    title: 'Alertes Info - Burundi',
    actions: [
      PopupMenuButton<String>(
        tooltip: 'Filtrer',
        icon: const Icon(Icons.filter_list),
        onSelected: (value) => setState(() => filter = value),
        itemBuilder: (_) => [
          for (final value in filters)
            PopupMenuItem(value: value, child: Text(value)),
        ],
      ),
    ],
    children: [
      const DemoLabel('Exemples fictifs · Éducation aux médias'),
      Wrap(
        spacing: 6,
        children: [
          for (final value in filters)
            FilterChip(
              label: Text(value),
              selected: filter == value,
              onSelected: (_) => setState(() => filter = value),
            ),
        ],
      ),
      const SizedBox(height: 9),
      for (final (index, alert) in alerts.indexed)
        if (filter == 'Toutes' || alert.$3 == filter)
          Panel(
            onTap: () => context.push('/alertes/$index'),
            child: column([
              StatusTag(
                alert.$3,
                color: statusColor(alert.$3),
                icon: Icons.info_outline,
              ),
              const SizedBox(height: 10),
              heading(alert.$1, 18),
              const SizedBox(height: 5),
              Text(alert.$2, style: const TextStyle(color: muted, height: 1.4)),
              TextButton.icon(
                onPressed: () => share(
                  context,
                  'Exercice fictif TruthSpeaks · ${alert.$1}\n${alert.$2}',
                ),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Partager'),
              ),
            ]),
          ),
    ],
  );
}

class AlertDetail extends StatelessWidget {
  const AlertDetail({super.key, required this.index});
  final int index;
  @override
  Widget build(BuildContext context) {
    if (index < 0 || index >= alerts.length) {
      return const Page(title: 'Alerte introuvable', children: []);
    }
    final alert = alerts[index];
    return Page(
      title: 'Détail de l’alerte',
      children: [
        note('Exercice fictif'),
        section(alert.$1),
        Panel(
          child: column([
            note(alert.$3, color: statusColor(alert.$3)),
            const SizedBox(height: 8),
            Text(alert.$2),
          ]),
        ),
        section('Éléments de vérification'),
        const Panel(
          child: Text(
            'Exemple pédagogique intégré à la démo. Aucune source externe, publication réelle ou correction.',
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => share(
            context,
            'Exercice fictif TruthSpeaks · ${alert.$1}\n${alert.$2}',
          ),
          icon: const Icon(Icons.share_outlined),
          label: const Text('Partager avec le contexte'),
        ),
      ],
    );
  }
}

Future<void> share(BuildContext context, String value) async {
  try {
    await const MethodChannel(
      'truthspeaks/share',
    ).invokeMethod<void>('shareText', value);
    return;
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: value));
  } on PlatformException {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Partage indisponible.')));
    }
    return;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Texte avec contexte copié.')));
  }
}

Future<List<String>?> form(
  BuildContext context,
  String title,
  List<String> labels, {
  List<String> initial = const [],
  String? Function(List<String>)? validate,
}) => showDialog<List<String>>(
  context: context,
  builder: (_) => EntryForm(
    title: title,
    labels: labels,
    initial: initial,
    validate: validate,
  ),
);

class EntryForm extends StatefulWidget {
  const EntryForm({
    super.key,
    required this.title,
    required this.labels,
    required this.initial,
    this.validate,
  });
  final String title;
  final List<String> labels;
  final List<String> initial;
  final String? Function(List<String>)? validate;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  late final controllers = List.generate(
    widget.labels.length,
    (i) => TextEditingController(
      text: i < widget.initial.length ? widget.initial[i] : '',
    ),
  );
  String? error;
  @override
  void dispose() {
    for (final controller in controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: column([
      for (final (index, label) in widget.labels.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: controllers[index],
            maxLength: label == 'Description' ? 1500 : 240,
            decoration: InputDecoration(counterText: '', labelText: label),
            maxLines: label == 'Description' ? 3 : 1,
          ),
        ),
      if (error != null) note(error!, color: Colors.red.shade800),
    ]),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () {
          final values = controllers
              .map((controller) => controller.text.trim())
              .toList();
          final validate =
              widget.validate ??
              (values) => values.any((value) => value.isEmpty)
                  ? 'Remplis tous les champs.'
                  : null;
          final issue = validate(values);
          if (issue == null) {
            Navigator.pop(context, values);
          } else {
            setState(() => error = issue);
          }
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

List<Record> visibleDebates(BuildContext context) => context.demo
    .rows('debates')
    .where(
      (row) =>
          row['hidden'] != true &&
          !(context.demo.state['blocked'] as List).contains(row['author']),
    )
    .toList();

class Debates extends StatefulWidget {
  const Debates({super.key});
  @override
  State<Debates> createState() => _DebatesState();
}

class _DebatesState extends State<Debates> {
  String query = '';
  String category = 'Tous';
  bool trending = false;
  int limit = 12;

  @override
  Widget build(BuildContext context) {
    context.snapshot;
    final rows = visibleDebates(context)
        .where(
          (row) =>
              (category == 'Tous' || row['category'] == category) &&
              ('${row['title']} ${row['body']}').toLowerCase().contains(query),
        )
        .toList();
    if (trending) {
      rows.sort(
        (a, b) => (b['comments'] as List).length.compareTo(
          (a['comments'] as List).length,
        ),
      );
    }
    return Page(
      title: 'Débats',
      fab: FloatingActionButton.extended(
        heroTag: 'debate',
        onPressed: () => editDebate(context),
        icon: const Icon(Icons.add),
        label: const Text('Créer un débat'),
      ),
      children: [
        DemoLabel(context.strings.demo),
        TextField(
          onChanged: (value) => setState(() {
            query = value.trim().toLowerCase();
            limit = 12;
          }),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher un débat',
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final value in ['Tous', ...categories])
              FilterChip(
                label: Text(value),
                selected: category == value,
                onSelected: (_) => setState(() {
                  category = value;
                  limit = 12;
                }),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Afficher les tendances'),
          value: trending,
          onChanged: (value) => setState(() => trending = value),
        ),
        if (rows.isEmpty)
          const Panel(child: Text('Aucun débat ne correspond à ta recherche.')),
        for (final row in rows.take(limit)) DebateTile(row: row),
        if (rows.length > limit)
          TextButton(
            onPressed: () => setState(() => limit += 12),
            child: const Text('Afficher plus'),
          ),
      ],
    );
  }
}

class DebateTile extends StatelessWidget {
  const DebateTile({super.key, required this.row});
  final Record row;
  @override
  Widget build(BuildContext context) => Panel(
    onTap: () => context.go('/debats/${row['id']}'),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconTile(Icons.forum_outlined),
        const SizedBox(width: 12),
        Expanded(
          child: column([
            note(row['category']),
            const SizedBox(height: 5),
            heading(row['title'], 16),
            const SizedBox(height: 7),
            Text(
              '${(row['comments'] as List).where((item) => item['hidden'] != true).length} commentaire(s) · ${row['author']}',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 12, left: 5),
          child: Icon(Icons.chevron_right, color: muted, size: 19),
        ),
      ],
    ),
  );
}

Future<void> editDebate(BuildContext context, [Record? row]) async {
  final fields = await form(
    context,
    row == null ? 'Créer un débat' : 'Modifier le débat',
    [
      'Titre',
      'Description',
      'Catégorie (${categories.join(', ')})',
      'Anonyme ? oui / non',
    ],
    initial: [
      row?['title'] ?? '',
      row?['body'] ?? '',
      row?['category'] ?? categories.first,
      row?['author'] == 'Anonyme' ? 'oui' : 'non',
    ],
    validate: (v) =>
        v[0].length < 5 ||
            v[1].length < 5 ||
            !categories.contains(v[2]) ||
            !['oui', 'non'].contains(v[3].toLowerCase())
        ? 'Vérifie le titre, la description, la catégorie et le choix anonyme.'
        : null,
  );
  if (fields == null || !context.mounted) return;
  final demo = context.demo;
  final id = row?['id'] as String? ?? demo.id();
  final content = {
    'title': fields[0],
    'body': fields[1],
    'category': fields[2],
    'author': fields[3].toLowerCase() == 'oui' ? 'Anonyme' : demo.state['name'],
  };
  if (row == null) {
    demo.update(
      (next) => next['debates'].insert(0, {
        'id': id,
        ...content,
        'own': true,
        'liked': false,
        'comments': <Record>[],
      }),
      activity: true,
    );
    context.go('/debats/$id');
  } else {
    demo.change('debates', id, (row) => row.addAll(content));
  }
}

Future<void> report(
  BuildContext context,
  String type,
  String target,
  String label, {
  String? debate,
}) async {
  final reason = await form(context, 'Signaler ce contenu', ['Motif']);
  if (reason == null || !context.mounted) return;
  final demo = context.demo;
  if (demo
      .rows('reports')
      .any(
        (row) =>
            row['type'] == type &&
            row['target'] == target &&
            row['status'] == 'En attente',
      )) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ce signalement est déjà en attente.')),
    );
    return;
  }
  demo.update(
    (next) => next['reports'].add({
      'id': demo.id(),
      'type': type,
      'target': target,
      'label': label,
      'debate': debate,
      'reason': reason.single,
      'status': 'En attente',
    }),
  );
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Signalement envoyé à la file locale.')),
  );
}

class DebateDetail extends StatefulWidget {
  const DebateDetail({super.key, required this.id});
  final String id;
  @override
  State<DebateDetail> createState() => _DebateDetailState();
}

class _DebateDetailState extends State<DebateDetail> {
  final composer = TextEditingController();
  bool anonymous = false;
  String? replyTo;
  @override
  void dispose() {
    composer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = context.snapshot;
    final demo = context.demo;
    final row = demo.find('debates', widget.id);
    if (row == null ||
        row['hidden'] == true ||
        (snapshot['blocked'] as List).contains(row['author'])) {
      return const Page(title: 'Débat indisponible', children: []);
    }
    final comments = (row['comments'] as List)
        .cast<Record>()
        .where(
          (item) =>
              item['hidden'] != true &&
              !(snapshot['blocked'] as List).contains(item['author']),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: heading('Débat'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Actions du débat',
            onSelected: (action) async {
              switch (action) {
                case 'Modifier':
                  await editDebate(context, row);
                case 'Supprimer':
                  if (await confirm(context, 'Supprimer ce débat ?') &&
                      context.mounted) {
                    demo.update(
                      (next) => next['debates'].removeWhere(
                        (item) => item['id'] == widget.id,
                      ),
                    );
                    context.go('/debats');
                  }
                case 'Signaler':
                  await report(context, 'debates', widget.id, row['title']);
                case 'Bloquer':
                  demo.update((next) => next['blocked'].add(row['author']));
                  context.go('/debats');
              }
            },
            itemBuilder: (_) => [
              for (final item
                  in row['own'] == true
                      ? ['Modifier', 'Supprimer', 'Signaler']
                      : ['Signaler', 'Bloquer'])
                PopupMenuItem(value: item, child: Text(item)),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    const CircleAvatar(child: Icon(Icons.person_outline)),
                    const SizedBox(width: 10),
                    Expanded(child: note(row['author'])),
                  ],
                ),
                const SizedBox(height: 12),
                heading(row['title'], 24),
                const SizedBox(height: 8),
                Text(row['body']),
                TextButton.icon(
                  onPressed: () => demo.change(
                    'debates',
                    widget.id,
                    (item) => item['liked'] = item['liked'] != true,
                  ),
                  icon: Icon(
                    row['liked'] == true
                        ? Icons.favorite
                        : Icons.favorite_border,
                  ),
                  label: Text(
                    row['liked'] == true ? 'J’aime · 1' : 'J’aime · 0',
                  ),
                ),
                section('${comments.length} commentaire(s)'),
                if (comments.isEmpty) const Text('Commence la discussion.'),
                for (final item in comments)
                  Panel(
                    child: column([
                      Row(
                        children: [
                          Expanded(child: note(item['author'])),
                          PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'Répondre') {
                                setState(() => replyTo = item['id']);
                              } else if (action == 'Signaler') {
                                await report(
                                  context,
                                  'comments',
                                  item['id'],
                                  item['body'],
                                  debate: widget.id,
                                );
                              } else if (action == 'Modifier') {
                                final values = await form(
                                  context,
                                  'Modifier ton commentaire',
                                  ['Commentaire'],
                                  initial: [item['body']],
                                );
                                if (values != null && mounted) {
                                  demo.change('debates', widget.id, (debate) {
                                    (debate['comments'] as List)
                                            .cast<Record>()
                                            .firstWhere(
                                              (comment) =>
                                                  comment['id'] == item['id'],
                                            )['body'] =
                                        values.single;
                                  });
                                }
                              } else if (await confirm(
                                    context,
                                    'Supprimer ce commentaire ?',
                                  ) &&
                                  mounted) {
                                demo.change(
                                  'debates',
                                  widget.id,
                                  (debate) => debate['comments'].removeWhere(
                                    (comment) => comment['id'] == item['id'],
                                  ),
                                );
                              }
                            },
                            itemBuilder: (_) => [
                              for (final action in [
                                'Répondre',
                                'Signaler',
                                if (item['own'] == true) ...[
                                  'Modifier',
                                  'Supprimer',
                                ],
                              ])
                                PopupMenuItem(
                                  value: action,
                                  child: Text(action),
                                ),
                            ],
                          ),
                        ],
                      ),
                      if (item['parent'] != null)
                        const Text('↳ Réponse', style: TextStyle(color: blue)),
                      Text(item['body']),
                    ]),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: column([
                Wrap(
                  spacing: 7,
                  children: [
                    FilterChip(
                      label: const Text('Anonyme'),
                      selected: anonymous,
                      onSelected: (value) => setState(() => anonymous = value),
                    ),
                    if (replyTo != null)
                      InputChip(
                        label: const Text('Réponse'),
                        onDeleted: () => setState(() => replyTo = null),
                      ),
                  ],
                ),
                if (anonymous)
                  const Text(
                    'Ton nom est masqué publiquement. En ligne, le serveur conserve le lien avec ton compte.',
                  ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: composer,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          hintText: 'Écris un commentaire…',
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Envoyer le commentaire',
                      onPressed: () {
                        final value = composer.text.trim();
                        if (value.isEmpty) return;
                        demo.change(
                          'debates',
                          widget.id,
                          (debate) => debate['comments'].add({
                            'id': demo.id(),
                            'body': value,
                            'author': anonymous ? 'Anonyme' : snapshot['name'],
                            'own': true,
                            'parent': replyTo,
                          }),
                          activity: true,
                        );
                        composer.clear();
                        setState(() => replyTo = null);
                      },
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, String question) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    ) ??
    false;

bool pollAvailable(Record row) => row['hidden'] != true;

class Polls extends StatelessWidget {
  const Polls({super.key});
  @override
  Widget build(BuildContext context) {
    context.snapshot;
    final polls = context.demo.rows('polls').where(pollAvailable).toList();
    return Page(
      title: 'Sondages',
      fab: FloatingActionButton.extended(
        heroTag: 'poll',
        icon: const Icon(Icons.add),
        label: const Text('Créer un Sondage'),
        onPressed: () async {
          final values = await form(
            context,
            'Créer un sondage',
            [
              'Question',
              'Choix 1',
              'Choix 2',
              'Choix 3 (facultatif)',
              'Choix 4 (facultatif)',
              'Choix 5 (facultatif)',
              'Choix 6 (facultatif)',
              'Catégorie',
              'Clôture dans N minutes (facultatif)',
            ],
            initial: ['', '', '', '', '', '', '', 'Communauté'],
            validate: (v) {
              final choices = v
                  .sublist(1, 7)
                  .where((item) => item.isNotEmpty)
                  .map((item) => item.toLowerCase())
                  .toList();
              final minutes = int.tryParse(v.last) ?? 0;
              if (v.first.length < 5 ||
                  v[7].isEmpty ||
                  choices.length < 2 ||
                  choices.toSet().length != choices.length) {
                return 'Indique une question, une catégorie et 2 à 6 choix différents.';
              }
              if (v.last.isNotEmpty && (minutes < 1 || minutes > 525600)) {
                return 'Saisis une durée de 1 à 525600 minutes.';
              }
              return null;
            },
          );
          if (values == null || !context.mounted) return;
          final demo = context.demo;
          final choices = values
              .sublist(1, 7)
              .where((choice) => choice.isNotEmpty)
              .toList();
          final minutes = int.tryParse(values.last);
          final id = demo.id();
          demo.update(
            (next) => next['polls'].insert(0, {
              'id': id,
              'title': values.first,
              'category': values[7],
              'choices': choices,
              'counts': List.filled(choices.length, 0),
              'vote': null,
              if (minutes != null)
                'closes': DateTime.now()
                    .toUtc()
                    .add(Duration(minutes: minutes))
                    .toIso8601String(),
            }),
            activity: true,
          );
          context.go('/sondages/$id');
        },
      ),
      children: [
        const DemoLabel(
          'Démo locale · Le premier sondage contient des votes fictifs.',
        ),
        if (polls.isEmpty)
          const Panel(child: Text('Aucun sondage disponible.')),
        for (final row in polls) PollCard(row: row),
      ],
    );
  }
}

class PollCard extends StatelessWidget {
  const PollCard({super.key, required this.row, this.detail = false});
  final Record row;
  final bool detail;
  @override
  Widget build(BuildContext context) {
    final counts = (row['counts'] as List).cast<int>();
    final total = counts.fold(0, (sum, count) => sum + count);
    final closed = DemoCubit.closed(row);
    return Panel(
      child: column([
        Wrap(
          spacing: 9,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const IconTile(Icons.bar_chart_rounded, size: 34),
            note(row['category']),
            StatusTag(
              closed ? 'Clos' : 'Actif',
              color: closed ? muted : const Color(0xff087443),
            ),
          ],
        ),
        const SizedBox(height: 10),
        heading(row['title'], 18),
        const SizedBox(height: 12),
        for (final (index, choice) in (row['choices'] as List).indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final ratio = total == 0 ? 0.0 : counts[index] / total;
                final canVote = detail && !closed && row['vote'] == null;
                return Material(
                  color: surface,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: canVote
                        ? () {
                            if (!context.demo.vote(row['id'], index)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Ce vote n’est plus disponible.',
                                  ),
                                ),
                              );
                            }
                          }
                        : null,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: constraints.maxWidth * ratio,
                              color: const Color(0xffd8e5ff),
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                if (row['vote'] == index)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 7),
                                    child: Icon(
                                      Icons.check_circle,
                                      color: blue,
                                      size: 18,
                                    ),
                                  ),
                                Expanded(child: Text(choice)),
                                Text(
                                  '${(ratio * 100).round()} %',
                                  style: const TextStyle(
                                    color: navy,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        Text('$total vote(s)${row['vote'] != null ? ' · Tu as voté' : ''}'),
        if (!detail)
          TextButton(
            onPressed: () => context.go('/sondages/${row['id']}'),
            child: const Text('Ouvrir le sondage'),
          ),
        if (detail && !closed && row['vote'] == null)
          const Text('Sélectionne une réponse pour voter.'),
      ]),
    );
  }
}

class PollDetail extends StatelessWidget {
  const PollDetail({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) {
    context.snapshot;
    final row = context.demo.find('polls', id);
    if (row == null || !pollAvailable(row)) {
      return const Page(title: 'Sondage indisponible', children: []);
    }
    return Page(
      title: 'Sondage',
      children: [
        PollCard(row: row, detail: true),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () => share(
                context,
                'Sondage de démo TruthSpeaks · ${row['title']}',
              ),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Partager'),
            ),
            TextButton.icon(
              onPressed: () => report(context, 'polls', id, row['title']),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Signaler'),
            ),
          ],
        ),
      ],
    );
  }
}

class Chat extends StatefulWidget {
  const Chat({super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final input = TextEditingController();
  final scroll = ScrollController();
  Timer? pending;
  String? retry;
  String? failure;
  bool waitingForGroq = false;
  int requestId = 0;
  bool get answering => waitingForGroq || pending != null;

  void cancelAnswer() {
    requestId++;
    pending?.cancel();
    pending = null;
    waitingForGroq = false;
  }

  @override
  void dispose() {
    pending?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.jumpTo(scroll.position.maxScrollExtent);
    }
  });

  Future<void> answerOnline(String text) async {
    final id = ++requestId;
    setState(() {
      retry = null;
      failure = null;
      waitingForGroq = true;
    });
    toBottom();
    try {
      final history = context.demo
          .rows('chat')
          .reversed
          .takeWhile((message) => message['online'] == true)
          .toList()
          .reversed;
      final result = await askTruthBot(history.toList());
      result['online'] = true;
      if (!mounted || requestId != id) return;
      context.demo.update((next) => next['chat'].add(result));
    } catch (error) {
      if (!mounted || requestId != id) return;
      debugPrint(
        'TruthBot request failed: ${error is TruthBotRequestError ? error.status : error.runtimeType}',
      );
      setState(() {
        retry = text;
        failure = error is TruthBotRequestError && error.status == 429
            ? 'Limite atteinte. Patiente une minute.'
            : 'TruthBot est indisponible. Vérifie ta connexion et réessaie.';
      });
    } finally {
      if (mounted && requestId == id) {
        setState(() => waitingForGroq = false);
        toBottom();
      }
    }
  }

  void answer(String text) {
    if (truthBotOnlineEnabled) {
      unawaited(answerOnline(text));
      return;
    }
    setState(() {
      retry = null;
      pending = Timer(const Duration(milliseconds: 420), () {
        if (!mounted) return;
        context.demo.update((next) => next['chat'].add(simulatedAnswer(text)));
        setState(() => pending = null);
        toBottom();
      });
    });
    toBottom();
  }

  @override
  Widget build(BuildContext context) {
    final messages = (context.snapshot['chat'] as List).cast<Record>();
    return Scaffold(
      appBar: AppBar(
        title: heading('TruthBot', 22),
        actions: [
          IconButton(
            tooltip: 'Nouvelle conversation',
            onPressed: () async {
              if (!await confirm(
                    context,
                    'Commencer une nouvelle conversation ?',
                  ) ||
                  !context.mounted) {
                return;
              }
              setState(() {
                cancelAnswer();
                retry = null;
                failure = null;
              });
              context.demo.update((next) => next['chat'] = <Record>[]);
            },
            icon: const Icon(Icons.add_comment_outlined),
          ),
          IconButton(
            tooltip: 'À propos de TruthBot',
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'TruthBot',
              children: const [
                Text(
                  'Assistant d’éducation aux médias. En démo, ses réponses sont simulées et ne s’appuient sur aucune recherche externe.',
                ),
              ],
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Panel(
                color: const Color(0xffe7f0ff),
                child: Row(
                  children: [
                    const IconTile(Icons.smart_toy_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: column([
                        heading('Ton Assistant Anti-Désinformation', 16),
                        note(
                          truthBotOnlineEnabled
                              ? 'Groq · Messages envoyés en ligne'
                              : 'Démo · Réponses simulées',
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  const TruthBotMessage(
                    text:
                        'Bonjour ! Partage une affirmation ou demande comment vérifier un message.',
                  ),
                  for (final message in messages)
                    TruthBotMessage(
                      text: message['answer'],
                      fromUser: message['role'] == 'user',
                      status: message['state'],
                      steps: (message['steps'] as List? ?? const [])
                          .whereType<String>()
                          .toList(),
                      safetyNote: message['safety_note'],
                    ),
                  if (answering)
                    Row(
                      children: [
                        const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              cancelAnswer();
                              retry = messages.lastOrNull?['answer'];
                            });
                          },
                          child: const Text('Annuler'),
                        ),
                      ],
                    ),
                  if (failure != null) Text(failure!),
                  if (retry != null)
                    TextButton(
                      onPressed: () => answer(retry!),
                      child: const Text('Réessayer'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      maxLength: truthBotOnlineEnabled ? 360 : 1600,
                      decoration: const InputDecoration(
                        hintText: 'Écris ton message…',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Envoyer à TruthBot',
                    onPressed: answering
                        ? null
                        : () {
                            final text = input.text.trim();
                            if (text.isEmpty) return;
                            context.demo.update(
                              (next) => next['chat'].add({
                                'role': 'user',
                                'answer': text,
                                if (truthBotOnlineEnabled) 'online': true,
                              }),
                              activity: true,
                            );
                            input.clear();
                            answer(text);
                          },
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Challenge extends StatelessWidget {
  const Challenge({super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.snapshot;
    final complete = data['completed'] == true;
    return Page(
      title: 'Défi TruthBot',
      children: [
        note('Exercice fictif · Compte système'),
        section('Vrai ou faux ? Comment vérifier ?'),
        const Panel(
          child: Text(
            'Une capture d’écran prétend que tous les livres d’une bibliothèque imaginaire seront gratuits demain. Aucun lien ne permet de retrouver l’annonce.',
          ),
        ),
        if (!complete)
          FilledButton(
            onPressed: () async {
              final response = await form(
                context,
                'Propose une étape de vérification',
                ['Comment vérifier ?', 'Lien de preuve (facultatif)'],
                validate: (values) {
                  if (values[0].length < 12) {
                    return 'Décris ton étape en une phrase.';
                  }
                  final url = Uri.tryParse(values[1]);
                  if (values[1].isNotEmpty &&
                      (url == null ||
                          !['https', 'http'].contains(url.scheme) ||
                          url.host.isEmpty)) {
                    return 'Le lien doit commencer par https:// ou http://.';
                  }
                  return null;
                },
              );
              if (response == null || !context.mounted) return;
              context.demo.completeChallenge(response);
            },
            child: const Text('Participer'),
          ),
        if (complete) ...[
          section('Exercice terminé'),
          Panel(
            child: Text(
              (data['challengeResponse'] as List?)
                      ?.where((value) => value.toString().isNotEmpty)
                      .join('\n') ??
                  'Réponse enregistrée',
            ),
          ),
          const Panel(
            child: Text(
              'Explication de l’exercice · Une capture sans lien laisse l’affirmation non vérifiée. Cherche une annonce datée de la bibliothèque et demande une confirmation par un canal officiel.',
            ),
          ),
        ],
      ],
    );
  }
}

const notificationItems = [
  (
    'alert',
    'Un exercice est disponible',
    'Ouvre une alerte fictive et examine les éléments de vérification.',
    '/alertes/0',
  ),
  (
    'debate',
    'Une discussion est ouverte',
    'Comment vérifier une information avant de la partager ?',
    '/debats/welcome',
  ),
  (
    'poll',
    'Un sondage est ouvert',
    'Quel indice vérifies-tu en premier ?',
    '/sondages/sources',
  ),
];

class Notifications extends StatelessWidget {
  const Notifications({super.key});
  @override
  Widget build(BuildContext context) {
    final state = context.snapshot;
    return Page(
      title: 'Notifications',
      actions: [
        IconButton(
          tooltip: 'Tout marquer comme lu',
          onPressed: () => context.demo.update(
            (next) => next['read'] = notificationItems
                .map((item) => item.$1)
                .toList(),
          ),
          icon: const Icon(Icons.done_all),
        ),
      ],
      children: [
        if (state['notifications'] != true)
          const Panel(
            child: Text(
              'Les notifications de démo sont désactivées dans ton profil.',
            ),
          ),
        if (state['notifications'] == true)
          for (final item in notificationItems)
            Panel(
              onTap: () {
                context.demo.update((next) {
                  if (!next['read'].contains(item.$1)) {
                    next['read'].add(item.$1);
                  }
                });
                context.go(item.$4);
              },
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  (state['read'] as List).contains(item.$1)
                      ? Icons.drafts_outlined
                      : Icons.mark_email_unread_outlined,
                  color: blue,
                ),
                title: heading(item.$2, 16),
                subtitle: Text(item.$3),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
      ],
    );
  }
}

class Profile extends StatelessWidget {
  const Profile({super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.snapshot;
    final demo = context.demo;
    final contributions =
        demo
            .rows('debates')
            .fold(
              0,
              (total, row) =>
                  total +
                  (row['own'] == true ? 1 : 0) +
                  (row['comments'] as List)
                      .where((item) => item['own'] == true)
                      .length,
            ) +
        demo.rows('polls').where((row) => row['id'] != 'sources').length;
    return Page(
      title: 'Profil',
      children: [
        DemoLabel(context.strings.demo),
        Panel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconTile(Icons.person_outline, size: 53),
            title: heading(data['name'], 19),
            subtitle: const Text('Profil local · Français'),
            trailing: IconButton(
              tooltip: 'Modifier le nom',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final value = await form(
                  context,
                  'Modifier le profil',
                  ['Nom d’affichage'],
                  initial: [data['name']],
                );
                if (value != null &&
                    value.single.length <= 50 &&
                    context.mounted) {
                  demo.update((next) => next['name'] = value.single);
                }
              },
            ),
          ),
        ),
        section('Ton Impact'),
        Row(
          children: [
            Expanded(
              child: stat(
                Icons.check_circle_outline,
                Colors.green.shade800,
                data['completed'] == true ? '1' : '0',
                'Exercices vérifiés',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: stat(
                Icons.local_fire_department_outlined,
                Colors.brown.shade700,
                '${demo.streak}',
                'Jours de suite',
              ),
            ),
          ],
        ),
        Panel(
          child: Text(
            '$contributions contribution(s) · ${data['completed'] == true ? 1 : 0} point pédagogique',
          ),
        ),
        section('Paramètres'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Notifications de la démo'),
          value: data['notifications'] == true,
          onChanged: (value) =>
              demo.update((next) => next['notifications'] = value),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.language),
          title: const Text('Langue · Français'),
          subtitle: const Text('Kirundi et anglais prévus'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Confidentialité et conditions'),
          onTap: () => showAboutDialog(
            context: context,
            applicationName: 'TruthSpeaks',
            children: const [
              Text(
                'Démo éducative locale. Ne saisis aucune donnée personnelle sensible. Les contenus et conversations restent sur cet appareil. Tu peux effacer les données depuis ce profil.',
              ),
            ],
          ),
        ),
        for (final person in data['blocked'] as List)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(person),
            trailing: TextButton(
              onPressed: () =>
                  demo.update((next) => next['blocked'].remove(person)),
              child: const Text('Débloquer'),
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.fact_check_outlined),
          title: const Text('Révision locale · Démo'),
          onTap: () => context.push('/profil/revision'),
        ),
        OutlinedButton(
          onPressed: () {
            demo.update((next) => next['entered'] = false);
            context.go('/bienvenue');
          },
          child: const Text('Quitter la démo'),
        ),
        TextButton(
          onPressed: () async {
            if (await confirm(context, 'Effacer les données locales ?') &&
                context.mounted) {
              demo.update(
                (next) => next
                  ..clear()
                  ..addAll(seed()),
              );
              context.go('/bienvenue');
            }
          },
          child: const Text('Effacer mes données locales'),
        ),
      ],
    );
  }
}

class Review extends StatelessWidget {
  const Review({super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.snapshot;
    final reports = (data['reports'] as List).cast<Record>().reversed;
    return Page(
      title: 'Révision locale',
      children: [
        note('Démo · Les décisions restent sur cet appareil.'),
        section('Signalements'),
        if (reports.isEmpty) const Panel(child: Text('Aucun signalement.')),
        for (final report in reports)
          Panel(
            child: column([
              note(report['status']),
              heading(report['label'], 17),
              Text(report['reason']),
              if (report['rationale'] != null) Text(report['rationale']),
              if (report['status'] == 'En attente')
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => resolve(context, report, false),
                      child: const Text('Conserver'),
                    ),
                    TextButton(
                      onPressed: () => resolve(context, report, true),
                      child: const Text('Masquer'),
                    ),
                  ],
                ),
            ]),
          ),
      ],
    );
  }

  Future<void> resolve(BuildContext context, Record report, bool hide) async {
    final reason = await form(context, 'Enregistrer la décision', [
      'Justification',
    ]);
    if (reason == null || !context.mounted) return;
    context.demo.update((next) {
      final current = (next['reports'] as List).cast<Record>().firstWhere(
        (item) => item['id'] == report['id'],
      );
      if (current['status'] != 'En attente') return;
      current.addAll({
        'status': hide ? 'Masqué' : 'Conservé',
        'rationale': reason.single,
        'reviewedAt': DateTime.now().toUtc().toIso8601String(),
      });
      if (!hide) return;
      final isComment = report['type'] == 'comments';
      final rows = (next[isComment ? 'debates' : report['type']] as List)
          .cast<Record>();
      final target = rows
          .where(
            (row) =>
                row['id'] == (isComment ? report['debate'] : report['target']),
          )
          .firstOrNull;
      if (isComment) {
        final comment = (target?['comments'] as List?)
            ?.cast<Record>()
            .where((item) => item['id'] == report['target'])
            .firstOrNull;
        if (comment != null) comment['hidden'] = true;
      } else if (target != null) {
        target['hidden'] = true;
      }
    });
  }
}
