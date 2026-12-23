import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/app_scaffold.dart';
import '../widgets/daily_missions_list.dart';

/// Page wrapper for [DailyMissionsList].
class MissionsPage extends StatelessWidget {
  const MissionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppScaffold(
      title: 'Nhiệm vụ hằng ngày',
      body: DailyMissionsList(),
    );
  }
}
