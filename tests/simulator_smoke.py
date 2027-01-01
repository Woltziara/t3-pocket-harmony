import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

deveco = Path(os.environ.get('DEVECO_HOME', '/Applications/DevEco-Studio.app/Contents'))
hdc = deveco / 'sdk/default/openharmony/toolchains/hdc'
target = os.environ.get('POCKET_QA_TARGET', '127.0.0.1:5555')
if target not in ('127.0.0.1:5555', '127.0.0.1:15555'):
    raise SystemExit('Use the dedicated loopback HarmonyOS simulator.')

bundle = 'com.oscarwoltz.t3pocketqa'
device_layout = '/data/local/tmp/pocket-qa-layout.json'


def device(*args):
    return subprocess.run([str(hdc), '-t', target, *args],
                          check=True, text=True, capture_output=True).stdout


def walk(node):
    yield node.get('attributes', {})
    for child in node.get('children', []):
        yield from walk(child)


def dump():
    with tempfile.TemporaryDirectory() as directory:
        local_layout = Path(directory) / 'layout.json'
        for attempt in range(3):
            local_layout.unlink(missing_ok=True)
            try:
                device('shell', 'uitest', 'dumpLayout', '-p', device_layout)
                device('file', 'recv', device_layout, str(local_layout))
                return list(walk(json.loads(local_layout.read_text(encoding='utf-8'))))
            except (OSError, json.JSONDecodeError, subprocess.CalledProcessError):
                if attempt==2:
                    raise
                time.sleep(.35)


def wait_for(*labels):
    for _ in range(12):
        rows = dump()
        texts = {row.get(key) for row in rows for key in ('text', 'hint', 'accessibilityText')}
        if all(label in texts for label in labels):
            return rows
        time.sleep(0.4)
    raise AssertionError('Missing on the simulator screen: ' + ', '.join(labels))


def act(label, value=None):
    rows = wait_for(label)
    row = next(row for row in rows if label in (row.get('text'), row.get('hint'), row.get('accessibilityText')))
    left, top, right, bottom = map(int, re.findall(r'-?\d+', row['bounds']))
    assert left < right and top < bottom
    x, y = str((left + right) // 2), str((top + bottom) // 2)
    if value is None:
        device('shell', 'uitest', 'uiInput', 'click', x, y)
    else:
        device('shell', 'uitest', 'uiInput', 'inputText', x, y, value)


def main():
    # The QA build has a different bundle and directs this pairing fixture to loopback.
    wait_for('扫描配对码', '或粘贴 HTTPS 配对链接')
    act('或粘贴 HTTPS 配对链接', 'https://studio.example/pair#token=test')
    act('确认连接')
    wait_for('修复周报导出')
    print('Simulator QA: synthetic pairing opened the Studio thread list.', flush=True)

    from simulator_workspace import click_key
    click_key('thread-filter-menu')
    act('工作流')
    act('Review fixture run')
    wait_for('等待', 'Approve the fixture result?', 'check fixture')
    click_key('workflow-step-check fixture')
    wait_for('Fixture checked')
    act('‹')
    wait_for('Approve the fixture result?', 'check fixture')
    act('Approve')
    act('确认')
    answered = wait_for('Fixture choice recorded', '完成')
    assert 'Approve' not in {row.get('text') for row in answered}
    assert '等待' not in {row.get('text') for row in answered}
    print('Simulator QA: answering a workflow question refreshed its status, result and question.', flush=True)

    act('‹')
    act('‹')
    act('修复周报导出')
    wait_for('检查结果', '☑  跨月日期', '☐  空白行', '复制')
    act('复制')
    wait_for('已复制代码')
    print('Simulator QA: native Markdown displayed the heading, checklist and code copy action.', flush=True)

    act('☰')
    act('周会摘要')
    draft = '目前进展如何？有哪些问题需要我决定？'
    act('＋')
    act('询问进度')
    wait_for(draft)
    assert 'success' in device('shell', 'aa', 'force-stop', bundle).lower()
    assert 'success' in device('shell', 'aa', 'start', '-a', 'EntryAbility', '-b', bundle).lower()
    wait_for('周会摘要', draft)
    print('Simulator QA: the selected thread and unsent text survived stopping the app.', flush=True)


if __name__ == '__main__':
    main()
