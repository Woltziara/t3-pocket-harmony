"""Run against the paired loopback fixture on the expanded QA simulator."""
import re
import time

from simulator_smoke import act, bundle, device, dump, wait_for


def click_key(key):
    for _ in range(12):
        row = next((item for item in dump() if item.get('key') == key), None)
        if row and row.get('enabled') != 'false':
            break
        time.sleep(.35)
    assert row and row.get('enabled') != 'false', key
    left, top, right, bottom = map(int, re.findall(r'-?\d+', row['bounds']))
    assert right > left and bottom > top
    device('shell', 'uitest', 'uiInput', 'click', str((left+right)//2), str((top+bottom)//2))
    time.sleep(.42)


def main():
    device('shell', 'aa', 'start', '-a', 'EntryAbility', '-b', bundle)
    wait_for('跨项目联调', '周会摘要', '修复周报导出')
    act('修复周报导出')
    wait_for('检查结果')
    wait_for('Open guide')
    click_key('thread-embedded-image')
    wait_for('关闭','Thread picture')
    click_key('media-close')
    click_key('thread-document:./note.md')
    wait_for('预览','note.md')
    act('‹')
    wait_for('检查结果')
    click_key('project-files')
    wait_for('src', 'sample-0.txt', '问题')
    click_key('file:src')
    wait_for('fixture.txt', 'sample-0.txt')
    click_key('file:src/fixture.txt')
    wait_for('Nested fixture content')
    wait_for('关闭自动换行', '复制全文')
    click_key('file-wrap')
    wait_for('自动换行', 'Nested fixture content')
    click_key('file-copy-source')
    click_key('file-wrap')
    wait_for('关闭自动换行', 'Nested fixture content')
    act('‹')
    wait_for('fixture.txt')
    click_key('file:src')
    assert all(row.get('key') != 'file:src/fixture.txt' for row in dump())
    click_key('file:note.md')
    wait_for('预览')
    click_key('file-toggle-view')
    rows = wait_for('Fixture note','源码')
    assert all(row.get('text') != '# Fixture note' for row in rows)
    act('Outside')
    wait_for('链接不属于当前项目或格式无效')
    act('关闭')
    click_key('embedded-image')
    wait_for('关闭','Diagram')
    click_key('media-close')
    preview = next(row for row in dump() if row.get('key') == 'open-video')
    if int(re.findall(r'\d+',preview['bounds'])[3]) > 2090:
        device('shell','uitest','uiInput','swipe','2510','1790','2510','1160','870')
        time.sleep(.7)
    click_key('open-video')
    wait_for('关闭','Demo clip','00:02')
    time.sleep(2.4)
    assert sum(r.get('text')=='00:02' for r in dump()) >= 2
    click_key('media-close')
    act('Open nested')
    wait_for('第 1 行  ·  Nested fixture content')
    act('‹')
    wait_for('Fixture note','源码')
    click_key('file-toggle-view')
    wait_for('预览')
    act('‹')
    wait_for('搜索文件')
    act('问题')
    rows = wait_for('搜索当前项目')
    assert any(row.get('key') == 'nav-问题' for row in rows)
    act('‹')
    check_account()
    act('年度报告')
    wait_for('22 次提问 · 1 个会话')
    act('‹')
    click_key('usage-tab-tokens')
    wait_for('300 tokens')
    click_key('usage-tab-cost')
    wait_for('$0.03')
    click_key('usage-tab-tokens')
    act('近 30 天')
    wait_for('300 tokens')
    act('24 小时')
    wait_for('300 tokens')
    act('‹')
    print('QA passed for nested files, shared tab and usage')


def check_account():
    assert bundle.endswith('qa')
    click_key('nav-用量')
    wait_for('剩余 85%', 'Fixture source · 1 个账号')
    act('Fixture source · 1 个账号')
    wait_for('codex · 查看限额')
    act('codex · 查看限额')
    wait_for('剩余 62%')
    act('切换到已用比例')
    wait_for('已用 38%')
    act('切换到剩余比例')
    wait_for('剩余 62%')
    act('‹')
    wait_for('codex · 查看限额')
    act('‹')
    print('QA subscription: HTTP quota account 62% remaining, 38% used and return',flush=True)


if __name__ == '__main__':
    main()
