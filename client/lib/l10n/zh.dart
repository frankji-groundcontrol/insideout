import 'zh_access.dart';
import 'zh_account.dart';
import 'zh_alerts.dart';
import 'zh_deadlines.dart';
import 'zh_plan.dart';
import 'zh_prd.dart';
import 'zh_prd_life.dart';
import 'zh_prd_history.dart';
import 'zh_roadmap.dart';
import 'zh_shell.dart';
import 'zh_workspace.dart';

const zhCN = <String, String>{
  ...zhShell,
  ...zhAccess,
  ...zhAccount,
  ...zhAlerts,
  ...zhDeadlines,
  ...zhWorkspace,
  ...zhRoadmap,
  ...zhPlan,
  ...zhPrd,
  ...zhPrdLife,
  ...zhPrdHistory,
};

const zhCoachSuggest = <String, List<String>>{
  'clarify': ['这到底解决了什么问题？', '目标用户是谁？', '它和现有方案相比有何不同？'],
  'draft': ['起草目标与成功指标。', '写一写核心用户故事。', '列出功能需求。'],
  'critique': ['这里哪些地方含糊或缺失？', '挑战一下范围——哪些该列为非目标？', '有哪些我没看到的风险？'],
  'plan': ['现在最该先处理什么？', '把 PRD 拆成任务。', '汇报目前的进展。'],
  'task': ['把这个任务拆成步骤。', '是什么卡住了它？', '汇报这个任务的进展。'],
  'finalize': ['把所有章节的语言收紧一遍。', '用一段话总结这份 PRD。', '这份 PRD 可以交给团队做了吗？'],
};
