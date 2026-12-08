// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n/app_localizations.dart';

class CommunityPage extends StatelessWidget {
  const CommunityPage({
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
                          AppLocalizations.of(context)!.slogan,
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

class HomeAlert extends StatelessWidget {
  const HomeAlert({super.key, required this.onTap});
  final VoidCallback onTap;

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
        onTap: onTap,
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

class DiscussionCard extends StatelessWidget {
  const DiscussionCard({
    super.key,
    required this.title,
    required this.category,
    required this.byline,
    required this.onTap,
  });
  final String title;
  final String category;
  final String byline;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Panel(
    onTap: onTap,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconTile(Icons.forum_outlined),
        const SizedBox(width: 12),
        Expanded(
          child: column([
            note(category),
            const SizedBox(height: 5),
            heading(title, 16),
            const SizedBox(height: 7),
            Text(byline, style: const TextStyle(color: muted, fontSize: 12)),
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

class PollResultsCard extends StatelessWidget {
  const PollResultsCard({
    super.key,
    required this.title,
    required this.category,
    required this.choices,
    required this.counts,
    required this.closed,
    this.selected,
    this.onOpen,
    this.onVote,
  });
  final String title;
  final String category;
  final List<String> choices;
  final List<int> counts;
  final bool closed;
  final int? selected;
  final VoidCallback? onOpen;
  final ValueChanged<int>? onVote;
  @override
  Widget build(BuildContext context) {
    final total = counts.fold(0, (sum, count) => sum + count);
    return Panel(
      child: column([
        Wrap(
          spacing: 9,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const IconTile(Icons.bar_chart_rounded, size: 34),
            note(category),
            StatusTag(
              closed ? 'Clos' : 'Actif',
              color: closed ? muted : const Color(0xff087443),
            ),
          ],
        ),
        const SizedBox(height: 10),
        heading(title, 18),
        const SizedBox(height: 12),
        for (final (index, choice) in choices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final ratio = total == 0 ? 0.0 : counts[index] / total;
                return Material(
                  color: surface,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onVote == null ? null : () => onVote!(index),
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
                                if (selected == index)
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
        Text('$total vote(s)${selected != null ? ' · Tu as voté' : ''}'),
        if (onOpen != null)
          TextButton(onPressed: onOpen, child: const Text('Ouvrir le sondage')),
        if (onVote != null) const Text('Sélectionne une réponse pour voter.'),
      ]),
    );
  }
}

class TruthNavigation extends StatelessWidget {
  const TruthNavigation({
    super.key,
    required this.index,
    required this.onSelected,
  });
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line)),
      ),
      child: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: onSelected,
        destinations: [
          NavigationIcon.home.destination(labels.home),
          NavigationIcon.debates.destination(labels.debates),
          NavigationIcon.polls.destination(labels.polls),
          NavigationIcon.bot.destination(labels.bot),
          NavigationIcon.profile.destination(labels.profile),
        ],
      ),
    );
  }
}

class TruthBotBanner extends StatelessWidget {
  const TruthBotBanner({super.key, required this.subtitle});
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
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
              note(subtitle),
            ]),
          ),
        ],
      ),
    ),
  );
}
