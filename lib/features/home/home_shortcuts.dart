import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 首页概览条等入口触发的跨 Tab 跳转；HomeShell 处理完立即置回空值，避免漏触发。
final ValueNotifier<int> shellTabRequest = ValueNotifier<int>(-1);

class ProjectHubSectionController extends Notifier<int> {
  @override
  int build() => 0;

  void select(int section) => state = section;
}

/// 项目页子视图：0 项目，1 收入。
final projectHubSectionProvider =
    NotifierProvider<ProjectHubSectionController, int>(
      ProjectHubSectionController.new,
    );

class IncomeUnreceivedOnlyController extends Notifier<bool> {
  @override
  bool build() => false;

  void setEnabled(bool value) => state = value;
}

/// 收入视图是否只看未结清。
final incomeUnreceivedOnlyProvider =
    NotifierProvider<IncomeUnreceivedOnlyController, bool>(
      IncomeUnreceivedOnlyController.new,
    );
