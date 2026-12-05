import 'package:flutter/material.dart';

import '../utils/help_content.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';
import 'tutorial/tutorial_controller.dart';

/// F12 Help & Guide: replay the tutorial, guide pages, and searchable
/// common problems.
class HelpScreen extends StatefulWidget {
  /// Show common problems before the guides.
  final bool problemsFirst;

  const HelpScreen({super.key, this.problemsFirst = false});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

/// One guide page or common problem.
class _Topic {
  final String id;
  final String title;
  final String body;

  const _Topic(this.id, this.title, this.body);

  bool matches(String query) =>
      title.toLowerCase().contains(query) || body.toLowerCase().contains(query);
}

class _HelpScreenState extends State<HelpScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Topic> get _guides => [
    for (final id in helpGuides)
      _Topic('guide-$id', tr('guide.$id.title'), tr('guide.$id.body')),
  ];

  List<_Topic> get _problems => [
    for (final id in helpFaqs)
      _Topic('faq-$id', tr('faq.$id.q'), tr('faq.$id.a')),
  ];

  /// Closes this screen and replays the tutorial (all, or some sections).
  void _replay([Set<String>? sections]) {
    Navigator.pop(context);
    tutorial.start(TutorialMode.replay, sections: sections);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text(tr('help.title')),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            key: const ValueKey('help-search'),
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: tr('help.search'),
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (query.isEmpty) ..._buildBrowse() else ..._buildResults(query),
        ],
      ),
    );
  }

  List<Widget> _buildBrowse() {
    final guides = [_title(tr('help.guides')), ..._guides.map(_tile)];
    final problems = [_title(tr('help.problems')), ..._problems.map(_tile)];
    return [
      _buildReplayCard(),
      if (widget.problemsFirst) ...[
        ...problems,
        ...guides,
      ] else ...[
        ...guides,
        ...problems,
      ],
    ];
  }

  List<Widget> _buildResults(String query) {
    final found = [
      ..._guides,
      ..._problems,
    ].where((t) => t.matches(query)).toList();
    if (found.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 30),
          child: Text(
            tr('help.noResults'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54),
          ),
        ),
      ];
    }
    return [for (final t in found) _tile(t, expanded: true)];
  }

  Widget _buildReplayCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCardBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('help.replayTitle'),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: kNavy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('help.replayBody'),
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('help-replay'),
            onPressed: _replay,
            style: FilledButton.styleFrom(backgroundColor: kNavy),
            icon: const Icon(Icons.play_arrow),
            label: Text(tr('help.replayAll')),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final section in replaySections)
                ActionChip(
                  key: ValueKey('help-replay-$section'),
                  label: Text(tr('help.section.$section')),
                  onPressed: () => _replay({section}),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: kNavy,
      ),
    ),
  );

  Widget _tile(_Topic topic, {bool expanded = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: ValueKey('${topic.id}-$expanded'),
          initiallyExpanded: expanded,
          shape: const Border(),
          title: Text(
            topic.title,
            style: const TextStyle(fontWeight: FontWeight.w600, color: kNavy),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(topic.body, style: const TextStyle(color: Colors.black87)),
          ],
        ),
      ),
    );
  }
}

/// The "?" quick links: open the guide, replay the tutorial, or common
/// problems.
Future<void> showHelpSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      void open(Widget screen) {
        Navigator.pop(sheetContext);
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('help-sheet-guide'),
              leading: const Icon(Icons.menu_book_outlined, color: kNavy),
              title: Text(tr('help.title')),
              onTap: () => open(const HelpScreen()),
            ),
            ListTile(
              key: const ValueKey('help-sheet-replay'),
              leading: const Icon(Icons.play_circle_outline, color: kNavy),
              title: Text(tr('help.replayAll')),
              onTap: () {
                Navigator.pop(sheetContext);
                tutorial.start(TutorialMode.replay);
              },
            ),
            ListTile(
              key: const ValueKey('help-sheet-problems'),
              leading: const Icon(Icons.help_outline, color: kNavy),
              title: Text(tr('help.problems')),
              onTap: () => open(const HelpScreen(problemsFirst: true)),
            ),
          ],
        ),
      );
    },
  );
}
