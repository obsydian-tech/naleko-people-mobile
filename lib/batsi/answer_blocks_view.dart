import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'batsi_models.dart';
import 'batsi_words.dart';

/// Draws the parts of an answer that are not the typed words: facts, checks,
/// tables and charts (NH-547, 4.4). Text is plain: a web address is never
/// tappable.
class AnswerExtras extends StatelessWidget {
  const AnswerExtras(this.blocks, {super.key});

  final List<AnswerBlock> blocks;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      for (final b in blocks)
        switch (b) {
          FactsBlock() => _Facts(b),
          ChecksBlock() => _Checks(b),
          TableBlock() => _Table(b),
          ChartBlock() => _Chart(b),
          _ => const SizedBox.shrink(),
        },
    ],
  );
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => text.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            header: true,
            child: Text(text, style: AppText.strong(context)),
          ),
        );
}

class _Facts extends StatelessWidget {
  const _Facts(this.block);

  final FactsBlock block;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(block.title),
        for (final (label, value) in block.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(label, style: AppText.small(context)),
                ),
                Expanded(
                  flex: 3,
                  child: Text(value, style: AppText.body(context)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Checks extends StatelessWidget {
  const _Checks(this.block);

  final ChecksBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Semantics(
        container: true,
        label: batsiWords.checks,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final row in block.items)
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Text(row.label, style: AppText.body(context)),
                  ),
                  StatusChip(
                    row.result,
                    icon: switch (row.tone) {
                      CheckTone.good => AppIcons.check,
                      CheckTone.bad => AppIcons.close,
                      CheckTone.waiting => AppIcons.clock,
                      CheckTone.look => AppIcons.alert,
                    },
                    color: switch (row.tone) {
                      CheckTone.good => c.ok,
                      CheckTone.bad || CheckTone.look => c.warn,
                      CheckTone.waiting => c.subtle,
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table(this.block);

  final TableBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget cell(String text, {bool head = false, bool num = false}) =>
        Container(
          width: 132,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          alignment: num ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            text,
            style: head
                ? AppText.small(context).copyWith(fontWeight: FontWeight.w600)
                : AppText.body(context).copyWith(fontSize: 15),
          ),
        );
    return AppCard(
      padding: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Title(block.title),
          // Sideways inside its own box.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              children: [
                Row(
                  children: [
                    for (final col in block.columns)
                      cell(col.$2, head: true, num: col.$3),
                  ],
                ),
                for (final row in block.rows)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: c.line)),
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < block.columns.length; i++)
                          cell(row[i], num: block.columns[i].$3),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (block.more.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 8),
              child: Text(block.more, style: AppText.small(context)),
            ),
        ],
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart(this.block);

  final ChartBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final top = block.bars
        .map((b) => b.$2)
        .fold<int>(1, (a, b) => b > a ? b : a);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(block.title),
          for (final (label, value) in block.bars)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Semantics(
                label: '$label: $value',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(label, style: AppText.small(context)),
                        ),
                        Text('$value', style: AppText.strong(context)),
                      ],
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Stack(
                        children: [
                          Container(height: 10, color: c.fill),
                          FractionallySizedBox(
                            widthFactor: value / top,
                            child: Container(height: 10, color: c.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
