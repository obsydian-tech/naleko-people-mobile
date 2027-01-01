import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'onboarding_api.dart';
import 'words.dart';

/// The four documents and where each stands, as the Documents panel in the
/// approved prototype draws them. The same panel opens from Home and from Me.
///
/// Only a document the person still has to send, or that HR sent back, can be
/// tapped. [onAdd] is given the type; null means there is nothing behind it
/// yet and the row says so.
class DocumentsPanel extends StatelessWidget {
  const DocumentsPanel({super.key, required this.documents, this.onAdd});

  final List<MyDocument> documents;
  final void Function(BuildContext context, MyDocument document)? onAdd;

  static String nameOf(String type) => switch (type) {
    'NATIONAL_ID' => onboardingWords.idShort,
    'BANK_CONFIRMATION' => onboardingWords.bankLetter,
    'MATRIC_CERTIFICATE' => onboardingWords.matric,
    'TERTIARY_QUALIFICATION' => onboardingWords.otherQualifications,
    _ => type,
  };

  static IconData _icon(String type) => switch (type) {
    'NATIONAL_ID' => AppIcons.idCard,
    'BANK_CONFIRMATION' => AppIcons.landmark,
    _ => AppIcons.fileText,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Semantics(
          header: true,
          child: Text(
            onboardingWords.documentsTitle,
            style: AppText.title(context).copyWith(fontSize: 22),
          ),
        ),
        AppList(
          children: [
            for (final d in documents)
              AppListItem(
                key: Key('doc-${d.type}'),
                icon: _icon(d.type),
                title: nameOf(d.type),
                subtitle: _line(d),
                trailing: switch (d.state) {
                  DocState.withHr => StatusChip(onboardingWords.withHr),
                  DocState.accepted => StatusChip(
                    onboardingWords.accepted,
                    icon: AppIcons.check,
                    color: c.accentInk,
                  ),
                  DocState.notUploaded => StatusChip(onboardingWords.add),
                  DocState.sentBack => StatusChip(onboardingWords.sentBack),
                },
                onTap: d.isIn ? null : () => _add(context, d),
              ),
          ],
        ),
      ],
    );
  }

  /// HR's reason and name, as HR wrote them, on a sent-back document.
  static String? _line(MyDocument d) {
    if (d.state != DocState.sentBack) return null;
    final by = d.returnedBy == null
        ? null
        : '${onboardingWords.from} ${d.returnedBy}';
    return [d.reason, by].whereType<String>().join('\n').trim().isEmpty
        ? null
        : [d.reason, by].whereType<String>().join('\n');
  }

  void _add(BuildContext context, MyDocument d) {
    final add = onAdd;
    if (add != null) {
      add(context, d);
    } else {
      showComingSoon(context, nameOf(d.type));
    }
  }
}
