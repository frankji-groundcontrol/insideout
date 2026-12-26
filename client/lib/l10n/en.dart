import 'en_access.dart';
import 'en_account.dart';
import 'en_alerts.dart';
import 'en_deadlines.dart';
import 'en_plan.dart';
import 'en_prd.dart';
import 'en_prd_life.dart';
import 'en_prd_history.dart';
import 'en_roadmap.dart';
import 'en_shell.dart';
import 'en_workspace.dart';

const enUS = <String, String>{
  ...enShell,
  ...enAccess,
  ...enAccount,
  ...enAlerts,
  ...enDeadlines,
  ...enWorkspace,
  ...enRoadmap,
  ...enPlan,
  ...enPrd,
  ...enPrdLife,
  ...enPrdHistory,
};

const enCoachSuggest = <String, List<String>>{
  'clarify': [
    'What problem is this really solving?',
    'Who are the target users?',
    'What makes this different from existing options?',
  ],
  'draft': [
    'Draft the goals and success metrics.',
    'Write the core user stories.',
    'List the functional requirements.',
  ],
  'critique': [
    'What is vague or missing here?',
    'Challenge the scope — what should be a non-goal?',
    'What risks am I not seeing?',
  ],
  'plan': [
    'What needs attention first?',
    'Turn the PRD into tasks.',
    'Report where we stand.',
  ],
  'task': [
    'Break this task into steps.',
    'What is holding this up?',
    'Report where this task stands.',
  ],
  'finalize': [
    'Tighten the language across all sections.',
    'Summarize this PRD in one paragraph.',
    'Is this ready to hand off to the team?',
  ],
};
