import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/privacy_cover.dart';
import '../hr/hr_words.dart';
import '../onboarding/words.dart';
import 'manager_words.dart';
import 'needs_controller.dart';
import 'needs_item.dart';

/// Loads the list when Home opens, and draws it with the same parts as HR's
/// Home (NH-554, A-7 to A-9, A-14, A-16). [whole] is a person with no
/// employee Home: the list is the whole Home, laid out as HR's.
class NeedsView extends StatefulWidget {
  const NeedsView({
    super.key,
    required this.controller,
    required this.onItem,
    required this.page,
    required this.adminOnly,
  });

  final NeedsController controller;

  /// A button on a card or row.
  final void Function(NeedItem item) onItem;

  /// Draws the whole Home around the children, as HR's Home does.
  final Widget Function(String? title, List<Widget> children) page;
  final bool adminOnly;

  @override
  State<NeedsView> createState() => _NeedsViewState();
}

class _NeedsViewState extends State<NeedsView> {
  @override
  void initState() {
    super.initState();
    // Home opens: read again.
    widget.controller.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => widget.page(_title(widget.controller), [
      // Names on this list stay out of the phone's app switcher.
      PrivacyCover(
        fill: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: needsChildren(
            context,
            widget.controller,
            onItem: widget.onItem,
            adminOnly: widget.adminOnly,
          ),
        ),
      ),
    ]),
  );
}

/// The heading: how many things wait. Null while reading, and while anything
/// could not be read and nothing is waiting: never "Nothing needs you" then.
String? _title(NeedsController c) {
  final items = c.items;
  if (items == null) return null;
  if (items.isEmpty) return c.missing ? null : hrWords.nothingNeedsYou;
  return '${items.length} ${items.length == 1 ? hrWords.thingNeedsYou : hrWords.thingsNeedYou}';
}

/// The heading of the list when it sits under an employee's own Home; null
/// when it should not be drawn at all.
String? needsSectionTitle(NeedsController c) {
  final items = c.items;
  if (items == null) return null;
  if (items.isEmpty) return null;
  return _title(c);
}

/// The cards and rows, and the "could not be loaded" line.
List<Widget> needsChildren(
  BuildContext context,
  NeedsController c, {
  required void Function(NeedItem item) onItem,
  required bool adminOnly,
  bool section = false,
}) {
  final items = c.items;
  if (items == null) {
    return [if (!section) const Center(child: AppSpinner())];
  }
  final rows = <Widget>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    if (i == 0 && !section) {
      rows.add(
        NowCard(
          key: ValueKey(item.key),
          title: item.title,
          detail: item.detail,
          chip: _chip(item),
          icon: _icon(item),
          buttonLabel: _button(item),
          onPressed: () => onItem(item),
        ),
      );
    } else {
      rows.add(
        ActionRow(
          key: ValueKey(item.key),
          icon: _icon(item),
          title: item.title,
          detail: '${item.detail}\n${_chip(item)}',
          buttonLabel: _button(item),
          onPressed: () => onItem(item),
        ),
      );
    }
  }
  if (items.isEmpty && !c.missing && !section) {
    rows.add(const Center(child: BigTick()));
    if (adminOnly) {
      rows.add(
        Text(
          managerWords.settingsOnWeb,
          textAlign: TextAlign.center,
          style: AppText.body(context),
        ),
      );
    }
  }
  if (c.missing) {
    rows.addAll([
      Text(managerWords.couldNotLoad, style: AppText.body(context)),
      BigButton(
        key: const Key('needs-try-again'),
        label: onboardingWords.tryAgain,
        onPressed: c.load,
      ),
    ]);
  }
  return rows;
}

String _chip(NeedItem i) => switch (i.kind) {
  NeedKind.feedback || NeedKind.decision => managerWords.interviews,
  NeedKind.offer => managerWords.offerApproval,
  NeedKind.request => managerWords.employeeRecord,
};

String _button(NeedItem i) => switch (i.kind) {
  NeedKind.feedback => managerWords.giveFeedback,
  NeedKind.decision => managerWords.decide,
  NeedKind.offer => managerWords.review,
  NeedKind.request => managerWords.check,
};

IconData _icon(NeedItem i) => switch (i.kind) {
  NeedKind.feedback => AppIcons.write,
  NeedKind.decision => AppIcons.briefcase,
  NeedKind.offer => AppIcons.fileText,
  NeedKind.request => AppIcons.idCard,
};

/// The list under an employee's own Home (A-8): its title is a heading, and
/// with nothing waiting and nothing missing the section is not drawn.
class NeedsSection extends StatefulWidget {
  const NeedsSection({
    super.key,
    required this.controller,
    required this.onItem,
    required this.adminOnly,
  });

  final NeedsController controller;
  final void Function(NeedItem item) onItem;
  final bool adminOnly;

  @override
  State<NeedsSection> createState() => _NeedsSectionState();
}

class _NeedsSectionState extends State<NeedsSection> {
  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final title = needsSectionTitle(c);
      final children = needsChildren(
        context,
        c,
        onItem: widget.onItem,
        adminOnly: widget.adminOnly,
        section: true,
      );
      if (children.isEmpty) return const SizedBox.shrink();
      return PrivacyCover(
        fill: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (title != null)
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppText.title(context).copyWith(fontSize: 22),
                ),
              ),
            ...children,
          ],
        ),
      );
    },
  );
}
