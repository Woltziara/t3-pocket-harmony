"""QA simulator only. Run once against a fresh, loopback ReviewMock from the thread list."""
import argparse
import re
import time
from simulator_workspace import click_key
from simulator_smoke import act, bundle, device, dump, wait_for


def note(route):
    print('QA review:', route, flush=True)


def find(pattern, scroll=True):
    for attempt in range(9):
        rows = dump()
        for row in rows:
            text = row.get('text', '')
            if not re.search(pattern, text) or row.get('enabled') == 'false':
                continue
            left, top, right, bottom = map(int, re.findall(r'-?\d+', row['bounds']))
            if left < right and top < bottom and 0 < (left+right)//2 < 3184 and 100 < (top+bottom)//2 < 2140:
                return text
        if scroll and attempt in (2, 5):
            device('shell', 'uitest', 'uiInput', 'swipe', '2300', '1710', '2300', '710', '700')
        time.sleep(.25)
    visible = [r.get('text') for r in rows if r.get('text')][-38:]
    raise AssertionError((pattern, visible))


def tap(pattern):
    label = find(pattern)
    act(label)
    time.sleep(.44)


def fill(placeholder, value):
    # Only target an editor already located by this paired QA fixture. A first-use keyboard
    # can interrupt delivery. A retry is permitted only after two unchanged field reads.
    def field(rows):
        candidates = [row for row in rows if placeholder in
                      (row.get('text'),row.get('hint'),row.get('accessibilityText'))]
        # Issue title is also the context label above the field. The editor is the
        # later matching node, below that static label. Never send input to the label.
        return candidates[-1] if candidates else None

    def input_field(row):
        left, top, right, bottom = map(int,re.findall(r'-?\d+',row['bounds']))
        assert left < right and top < bottom
        device('shell','uitest','uiInput','inputText',str((left+right)//2),str((top+bottom)//2),value)

    original = field(wait_for(placeholder))
    allowed = {value}
    if placeholder in ('QA description','QA issue'):
        allowed.add(placeholder + value)
    input_field(original)
    empty = retries = 0
    for _ in range(18):
        rows = dump()
        names = {row.get(k) for row in rows for k in ('text','accessibilityText','hint')}
        ime = any('小艺输入法' in (label or '') for label in names)
        if ime and {'退出应用','同意基本模式','同意全量模式'} <= names:
            act('退出应用')
            empty = 0
            continue
        if ime and {'取消','同意'} <= names:
            act('取消')
            empty = 0
            continue
        if ime:
            raise AssertionError('Unexpected keyboard privacy prompt, no response sent')
        current = next((row.get('text') for row in rows if row.get('text') in allowed),None)
        if current:
            return current
        editor = next((row for row in rows if
                       (row.get('key') and row.get('key') == original.get('key')) or
                       (row.get('bounds') == original.get('bounds') and row.get('type') == original.get('type'))),None)
        if editor is None:
            editor = field(rows)
        if editor and editor.get('text') in ('', None, placeholder):
            empty += 1
            if empty >= 2 and retries < 2:
                # Reuse the bounds of the identified field after the keyboard exits.
                assert '取消' in names or placeholder == '指定会话轮次'
                input_field(editor)
                retries += 1
                empty = 0
        else:
            empty = 0
        time.sleep(.35)
    raise AssertionError(('input did not settle', placeholder,
                           [row['text'] for row in rows if row.get('text') and len(row['text'])<55][-24:]))


def save(title):
    wait_for('确认'+title)
    act('确认'+title)
    time.sleep(.85)


def back(label):
    act('返回')
    wait_for(label)


def pick(person, option, result):
    tap('^'+person+' ·')
    tap('^○ '+option+'$')
    wait_for('✓ '+option)
    act('保存选择')
    save('保存选择')
    find('^'+person+' · '+result)


def run_pr():
    click_key('nav-PR')
    # Additional fixture-only sentinel before opening forms.
    wait_for('#73 · QA change', '作者')
    act('作者')
    act('qa-user')
    wait_for('#73 · Filtered QA change', '清空')
    note('PullRequestFilterSearch')
    act('清空')
    act('#73 · QA change')
    wait_for('QA change','更改文件 · 2','编辑标题')
    note('PullRequest')
    act('更改文件 · 2')
    wait_for('src/one.ts','加载更多文件')
    act('加载更多文件')
    wait_for('src/two.ts')
    note('PullRequestFiles')
    act('src/one.ts')
    wait_for('+after','下一个')
    act('下一个')
    wait_for('+second')
    act('上一个')
    wait_for('+after')
    note('PullRequestFile')
    click_key('review-line-0-1')
    act('行内评论')
    fill('填写内容','8')
    act('保存行内草稿')
    wait_for('+after')
    back('撰写评审 · 1 条行内评论')
    note('PullRequestInlineComment')
    act('撰写评审 · 1 条行内评论')
    find('^src/one.ts:1 · 8$')
    save('提交评审')
    wait_for('QA change','撰写评审 · 0 条行内评论')
    note('PullRequestReview')
    act('动态与讨论')
    find('^QA review saved$')
    tap('QA discussion')
    wait_for('回复讨论','继续阅读')
    act('继续阅读')
    wait_for('QA page two')
    act('回复讨论')
    fill('填写内容','9')
    save('回复讨论')
    tap('QA discussion')
    wait_for('9')
    act('解决讨论')
    save('解决讨论')
    find('已解决')
    note('PullRequestDiscussion')
    back('审查导读')
    act('审查导读')
    act('QA stop one')
    wait_for('QA summary')
    act('src/one.ts')
    wait_for('+after')
    back('QA summary')
    act('下一章')
    wait_for('QA stop two','QA summary two')
    note('PullRequestGuideStop')
    back('审查导读')
    back('动态与讨论')
    pick('审阅者','qa-reviewer','qa-reviewer')
    note('PullRequestReviewers')
    pick('标签','qa-ui','qa-ui')
    note('PullRequestLabels')
    tap('^编辑描述$')
    expected_body = fill('QA description','6')
    save('编辑描述')
    find('^'+re.escape(expected_body)+'$')
    note('PullRequestEdit')
    back('作者')


def open_git():
    # Some ArkUI menu triggers have no accessibilityText in the QA dump.
    # The branch icon is the adjacent full-width action to the right of Files.
    for _ in range(12):
        rows = dump()
        button = next((r for r in rows if r.get('key')=='project-files'
                       and r.get('enabled') != 'false'), None)
        if button:
            label = next((r for r in rows if r.get('accessibilityText')=='项目操作'),None)
            if any(row.get('key')=='project-actions-menu' for row in rows):
                click_key('project-actions-menu')
            elif label:
                act('项目操作')
            else:
                left,top,right,bottom = map(int,re.findall(r'-?\d+',button['bounds']))
                assert left < right and top < bottom
                device('shell','uitest','uiInput','click',str(right+(right-left)//2),str((top+bottom)//2))
            act('Git 与关联 PR')
            wait_for('刷新 Git 状态','分支')
            return
        time.sleep(.35)
    raise AssertionError('No active thread project toolbar')


def run_issue(args):
    # Project navigation belongs to the fixture thread, not the global PR list.
    # Start the next independent journey without an open inspector stealing focus.
    if not (args.from_issue or args.from_issue_edit):
        run_pr()
        assert bundle.endswith('qa')
        device('shell','aa','force-stop',bundle)
        device('shell','aa','start','-a','EntryAbility','-b',bundle)
        wait_for('修复周报导出')
        if not any(row.get('key')=='project-files' for row in dump()):
            act('修复周报导出')
        wait_for('检查结果')
    click_key('project-files')
    wait_for('问题','sample-0.txt')
    act('问题')
    wait_for('#42 · QA issue','负责人')
    if args.from_issue_edit:
        act('#42 · QA issue')
        wait_for('QA issue','编辑标题')
    else:
        act('负责人')
        act('qa-user')
        wait_for('#42 · Filtered QA issue')
        note('IssueFilterSearch')
        act('清空')
        act('#42 · QA issue')
        wait_for('QA issue','编辑标题')
        tap('^加载较早评论$')
        find('^QA older$')
        note('Issue')
        pick('负责人','QA','qa-user')
        note('IssueAssignees')
        pick('标签','qa-ui','qa-ui')
        note('IssueLabels')
    tap('^编辑标题$')
    expected_title = fill('QA issue','4')
    save('编辑标题')
    wait_for(expected_title)
    note('IssueEdit')
    back('负责人')
    device('shell','uitest','uiInput','keyEvent','Back')
    time.sleep(.55)
    if not any(row.get('key')=='project-files' for row in dump()):
        act('修复周报导出')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--from-issue', action='store_true', help='start at the isolated QA issue list')
    parser.add_argument('--from-issue-edit', action='store_true', help='start at QA issue title editing')
    parser.add_argument('--from-git', action='store_true', help='start at the fixture thread Git menu')
    args = parser.parse_args()
    if not bundle.endswith('qa'):
        raise SystemExit('QA simulator bundle required')
    device('shell','aa','start','-a','EntryAbility','-b',bundle)
    wait_for('修复周报导出')
    # Resolve the repository via its own conversation when the fixture has several projects.
    if args.from_git:
        from simulator_deeplinks import launch
        launch('t3-thread://v2/fixture-studio/qa-report')
        wait_for('Open guide')
    elif not any(x.get('key')=='project-files' for x in dump()):
        act('修复周报导出')
        wait_for('检查结果')
    if not args.from_git:
        run_issue(args)
    open_git()
    wait_for('刷新 Git 状态','分支','提交更改')
    find('src/one.ts')
    find('src/two.ts')
    note('GitOverview')
    fill('指定会话轮次','1')
    act('读取更改')
    wait_for('轮次更改','src/one.ts')
    back('刷新 Git 状态')
    act('工作区更改')
    wait_for('收起差异','src/one.ts')
    for label in ('展开差异','收起差异'):
        click_key('review-toggle:src/one.ts')
        rows = wait_for(label,'src/one.ts')
        assert any(row.get('key')=='review-toggle:src/one.ts' and row.get('text')==label for row in rows),label
    act('src/one.ts')
    wait_for('+after')
    note('ThreadReview')
    click_key('review-line-0-1')
    act('评审评论')
    wait_for('引用到会话')
    act('引用到会话')
    find('src/one.ts')
    note('ThreadReviewComment')
    open_git()
    act('关联 PR')
    rows = wait_for('关联 PR')
    if not any('qa/pocket #73' in (row.get('text') or '') for row in rows):
        wait_for('关联请求')
        act('关联请求')
        fill('填写内容','https://forge.test/qa/pocket/pull/73')
        save('关联请求')
    tap('qa/pocket #73')
    wait_for('QA change')
    back('关联 PR')
    note('ThreadPullRequests')
    back('刷新 Git 状态')
    act('提交更改')
    wait_for('main · 已选 2 个文件')
    tap(r'^✓ src/two\.ts ·')
    wait_for('main · 已选 1 个文件')
    find(r'^○ src/two\.ts ·')
    act('提交')
    wait_for('在 main 上执行 commit')
    note('GitConfirm')
    act('在 main 上执行 commit')
    wait_for('检查结果')
    open_git()
    wait_for('刷新 Git 状态')
    assert not any('src/one.ts' in row.get('text','') for row in dump())
    find('src/two.ts')
    note('GitCommit')
    act('分支')
    act('qa/ref')
    act('切换到 qa/ref')
    wait_for('刷新 Git 状态')
    find('^qa/ref')
    note('GitBranches')


if __name__ == '__main__':
    main()
