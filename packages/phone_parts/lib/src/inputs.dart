import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'parts.dart';
import 'theme.dart';

/// Draws the accent line of 2 around a field while someone types in it.
class _Typing extends StatelessWidget {
  const _Typing({
    required this.focus,
    required this.radius,
    required this.child,
  });

  final FocusNode focus;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: focus,
    builder: (context, child) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: focus.hasFocus
            ? Border.all(color: context.colors.accentInk, width: 2)
            : null,
      ),
      child: child,
    ),
    child: child,
  );
}

InputDecoration _bare(BuildContext context, String? hint) => InputDecoration(
  isCollapsed: true,
  border: InputBorder.none,
  hintText: hint,
  hintStyle: AppText.body(context).copyWith(color: context.colors.subtle),
);

/// One line to search with.
class SearchBox extends StatefulWidget {
  const SearchBox({
    super.key,
    required this.label,
    required this.controller,
    this.onChanged,
    this.onSubmitted,
  });

  /// Stands inside until something is typed, and is read out.
  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _Typing(
      focus: _focus,
      radius: 14,
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: c.fill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(AppIcons.search, size: 22, color: c.subtle),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                textInputAction: TextInputAction.search,
                cursorColor: c.accentInk,
                style: AppText.body(context).copyWith(fontSize: 16),
                decoration: _bare(context, widget.label).copyWith(
                  hintStyle: AppText.body(context)
                      .copyWith(fontSize: 16, color: c.subtle),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A field with its name above what is typed, for things already filled in.
class LabelledField extends StatefulWidget {
  const LabelledField({
    super.key,
    required this.label,
    required this.controller,
    this.keyboardType,
    this.action,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final ValueChanged<String>? onChanged;

  @override
  State<LabelledField> createState() => _LabelledFieldState();
}

class _LabelledFieldState extends State<LabelledField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MergeSemantics(
      child: _Typing(
        focus: _focus,
        radius: 16,
        // The name is part of the field: tapping it starts typing.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _focus.requestFocus,
          excludeFromSemantics: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.label, style: AppText.small(context)),
                TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.action,
                  onChanged: widget.onChanged,
                  cursorColor: c.accentInk,
                  style: AppText.strong(context),
                  decoration: _bare(context, null).copyWith(
                    contentPadding: const EdgeInsets.symmetric(vertical: 5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Room for a longer answer. Grows with what is typed.
class LongAnswer extends StatefulWidget {
  const LongAnswer({
    super.key,
    required this.label,
    required this.controller,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  @override
  State<LongAnswer> createState() => _LongAnswerState();
}

class _LongAnswerState extends State<LongAnswer> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _Typing(
      focus: _focus,
      radius: 22,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focus.requestFocus,
        excludeFromSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 110),
          padding: const EdgeInsets.all(16),
          alignment: Alignment.topLeft,
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(22),
          ),
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            minLines: 1,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            cursorColor: c.accentInk,
            style: AppText.body(context),
            decoration: _bare(context, widget.label),
          ),
        ),
      ),
    );
  }
}

/// Short choices as pills, such as the reasons for asking for a new photo.
/// With nothing to choose between ([chosen] always null) they are shortcuts.
class ChoicePills extends StatelessWidget {
  const ChoicePills({
    super.key,
    required this.choices,
    required this.onChosen,
    this.onChosenAt,
    this.chosen,
  });

  /// Gives the place in [choices] as well, for lists where two choices can
  /// have the same words.
  final ValueChanged<int>? onChosenAt;

  final List<String> choices;
  final String? chosen;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < choices.length; i++)
          Pressable(
            onTap: () {
              onChosen(choices[i]);
              onChosenAt?.call(i);
            },
            selected: chosen == null ? null : choices[i] == chosen,
            radius: 99,
            ink: choices[i] == chosen ? c.onAccent : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: choices[i] == chosen ? c.accent : c.card,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                choices[i],
                style: AppText.body(context).copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: choices[i] == chosen ? c.onAccent : c.ink,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Five squares, 1 to 5.
class ScoreButtons extends StatelessWidget {
  const ScoreButtons({
    super.key,
    required this.onScore,
    required this.readOut,
    this.score,
  });

  final int? score;
  final ValueChanged<int> onScore;

  /// What is read out for a square, such as "3 out of 5".
  final String Function(int score) readOut;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var n = 1; n <= 5; n++)
          Flexible(
            child: Pressable(
              onTap: () => onScore(n),
              selected: n == score,
              semanticLabel: readOut(n),
              radius: 18,
              child: Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '$n',
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.6),
                  style: AppText.heading(context).copyWith(
                    fontWeight: FontWeight.w700,
                    color: n == score ? c.accentInk : c.subtle,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One choice of a few, in rows under each other. Each row has a ring that
/// fills when chosen, a title and, if given, a line under it. Nothing has to
/// be chosen: [chosen] may be null. [onChanged] null switches the rows off.
class AppChoices<T> extends StatelessWidget {
  const AppChoices({
    super.key,
    required this.label,
    required this.choices,
    required this.onChanged,
    this.chosen,
    this.error,
    this.errorTurn = 0,
  });

  /// Names the group above the rows.
  final String label;

  /// A row for each: the value, its title and an optional line under it.
  final List<AppChoice<T>> choices;
  final T? chosen;
  final ValueChanged<T>? onChanged;

  /// Shown under the rows in the warning colour and read out when it appears.
  final String? error;

  /// Changes each time the same [error] is shown again, so it is read out again.
  final int errorTurn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ExcludeSemantics(child: Text(label, style: AppText.strong(context))),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                for (var i = 0; i < choices.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
                  _ChoiceRow(
                    choice: choices[i],
                    selected: chosen != null && choices[i].value == chosen,
                    onTap: onChanged == null
                        ? null
                        : () => onChanged!(choices[i].value),
                  ),
                ],
              ],
            ),
          ),
          if (error != null)
            Semantics(
              key: ValueKey('choices-error-$errorTurn'),
              container: true,
              liveRegion: true,
              child: Text(
                error!,
                key: const Key('choices-error'),
                style: AppText.small(context).copyWith(color: c.warn),
              ),
            ),
        ],
      ),
    );
  }
}

class AppChoice<T> {
  const AppChoice({required this.value, required this.title, this.subtitle});

  final T value;
  final String title;
  final String? subtitle;
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.choice,
    required this.selected,
    required this.onTap,
  });

  final AppChoice<dynamic> choice;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Its own reading: one of a set where only one can be chosen, not a button.
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: choice.title,
      hint: choice.subtitle,
      onTap: onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? c.accentInk : c.subtle,
                          width: 2,
                        ),
                      ),
                      child: selected
                          ? Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.accentInk,
                              ),
                            )
                          : null,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(choice.title, style: AppText.body(context)),
                        if (choice.subtitle != null)
                          Text(choice.subtitle!, style: AppText.small(context)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
