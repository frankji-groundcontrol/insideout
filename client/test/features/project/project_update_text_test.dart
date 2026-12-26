import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/project/project_update_text.dart';
import 'package:insideout/session/appearance.dart';

// The server writes feed lines in English; the reader sees their language
// (pho12). The left side is what store/roadmap_*.go and proposal_decisions.go
// write.
void main() {
  String say(String locale, String content, {String to = ''}) => updateText(
    content,
    Appearance(store: MemorySettingsStore(), locale: locale).t,
    to: to,
  );

  test('each line of the server is worded in Chinese', () {
    const said = {
      'Took on "Card \\"A\\""': '接手了“Card "A"”',
      'Delegated "Pay": by Friday\nplease': '委派了“Pay”：by Friday\nplease',
      'Handed back "Pay": away': '交回了“Pay”：away',
      '"Pay" has no owner now': '“Pay”现在没有负责人',
      'Finished "Pay"': '完成了“Pay”',
      'Moved the date of "Pay" from no date to 2027-01-02: late':
          '把“Pay”的日期从 无日期 改为 2027-01-02：late',
      'Agreed on 2027-01-02 for "Pay"': '同意“Pay”的日期 2027-01-02',
      'Suggested 2027-01-08 for "Pay" instead of 2027-01-02: busy':
          '建议把“Pay”的日期从 2027-01-02 改为 2027-01-08：busy',
      'Accepted 2027-01-08 for "Pay" instead of 2027-01-02':
          '接受“Pay”的新日期 2027-01-08（原为 2027-01-02）',
      'Kept 2027-01-02 for "Pay", not 2027-01-08':
          '保留“Pay”的日期 2027-01-02，没有改为 2027-01-08',
      'Accepted suggested roadmap changes: 3': '接受了 3 项路线图建议',
      'Deleted "Pay" (3 nodes), discarding 2 evidence, 1 done and 0 validated':
          '删除了“Pay”（任务 3 个，其中已完成 1、已验证 0，证据 2 条）',
      'Rebuilt the roadmap (3 nodes), discarding 2 evidence, 1 done and 0 '
              'validated':
          '重建了路线图（替换任务 3 个，其中已完成 1、已验证 0，证据 2 条）',
      '[proposal rejected] Add limits': '拒绝了建议：Add limits',
      'Took on the hard part today': 'Took on the hard part today',
    };
    for (final MapEntry(key: content, value: zh) in said.entries) {
      expect(say('zh-CN', content), zh);
    }
  });

  test('a handover names who got the task', () {
    expect(
      say('en-US', 'Delegated "Pay": soon', to: 'Mia'),
      'Delegated "Pay" to Mia: soon',
    );
    expect(say('en-US', 'Took on "Pay"', to: 'Mia'), 'Took on "Pay"');
  });
}
