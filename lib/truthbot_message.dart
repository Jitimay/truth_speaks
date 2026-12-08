// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import 'design.dart';

class TruthBotMessage extends StatelessWidget {
  const TruthBotMessage({
    super.key,
    required this.text,
    this.fromUser = false,
    this.status,
    this.steps = const [],
    this.safetyNote,
  });

  final String text;
  final bool fromUser;
  final String? status;
  final List<String> steps;
  final String? safetyNote;

  @override
  Widget build(BuildContext context) {
    if (fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: .83,
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            decoration: const BoxDecoration(
              color: blue,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(5),
              ),
            ),
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, height: 1.45),
            ),
          ),
        ),
      );
    }

    final reply = _structuredReply(text, steps);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: line),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomRight: Radius.circular(18),
          bottomLeft: Radius.circular(5),
        ),
      ),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                IconTile(Icons.smart_toy_outlined, size: 30),
                SizedBox(width: 8),
                Flexible(child: Text('TruthBot', style: _headingStyle)),
              ],
            ),
            if (status case final label?) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: StatusTag(
                  label,
                  color: const Color(0xff8a4b0c),
                  icon: Icons.info_outline,
                ),
              ),
            ],
            if (reply.summary.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(reply.summary, style: _bodyStyle),
            ],
            if (reply.steps.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(height: 1, color: line),
              const SizedBox(height: 11),
              const Text('Étapes de vérification', style: _headingStyle),
              const SizedBox(height: 8),
              for (final (index, step) in reply.steps.indexed)
                Padding(
                  padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        constraints: const BoxConstraints(minWidth: 23),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xffe6edff),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          '${index + 1}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: blue,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(child: Text(step, style: _bodyStyle)),
                    ],
                  ),
                ),
            ],
            if (safetyNote case final note? when note.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(note, style: _bodyStyle.copyWith(color: muted)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _headingStyle = TextStyle(
    color: ink,
    fontWeight: FontWeight.w800,
  );
  static const _bodyStyle = TextStyle(color: ink, height: 1.47);
}

// Older Groq replies sometimes put a second, more detailed numbered list in
// the summary. Display that list once and retain its full text.
({String summary, List<String> steps}) _structuredReply(
  String text,
  List<String> steps,
) {
  final items = RegExp(
    r'(?:^|\s)([1-9])[.)]\s+(?=\S)',
  ).allMatches(text).toList();
  if (items.length < 2 ||
      items.indexed.any(
        (item) => int.parse(item.$2.group(1)!) != item.$1 + 1,
      )) {
    return (summary: text.trim(), steps: steps);
  }
  return (
    summary: text
        .substring(0, items.first.start)
        .trim()
        .replaceFirst(RegExp(r':$'), '')
        .trimRight(),
    steps: [
      for (final (index, item) in items.indexed)
        text
            .substring(
              item.end,
              index + 1 < items.length ? items[index + 1].start : text.length,
            )
            .trim(),
    ],
  );
}
