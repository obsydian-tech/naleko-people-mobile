import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'alerts_controller.dart';
import 'alerts_words.dart';

/// One row above Auto/Light/Dark, only when the iPhone says plainly "denied".
/// A tap opens this app's page in the iPhone's Settings. Coming back with
/// alerts turned on hides it (the controller sees it on return).
class AlertsOffRow extends StatelessWidget {
  const AlertsOffRow({super.key, required this.alerts});

  final AlertsController? alerts;

  @override
  Widget build(BuildContext context) {
    final alerts = this.alerts;
    if (alerts == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: alerts,
      builder: (context, _) {
        if (!alerts.showOffRow) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AppList(
            children: [
              AppListItem(
                key: const Key('alerts-off'),
                icon: AppIcons.bell,
                title: alertsWords.off,
                subtitle: alertsWords.turnOn,
                onTap: alerts.openSettings,
              ),
            ],
          ),
        );
      },
    );
  }
}
