"""Destructive actions confined to a synthetic studio with a test-only target."""
from simulator_smoke import device,dump,act,bundle,wait_for
from simulator_workspace import click_key
import re
import time

def labels():
    return [x.get('text') or x.get('accessibilityText') or x.get('hint') or '' for x in dump()]

def tools(label):
    click_key('thread-actions-open')
    act(label)

def back():
    act('‹')
    wait_for('检查结果')

def run():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    act('修复周报导出')
    wait_for('检查结果','Open guide')
    # Use a terminal session explicitly set up without any write or operate scopes.
    act('>_')
    wait_for('term-1','term-2')
    click_key('terminal-tab-term-2')
    rows = wait_for('term-2')
    assert any('只读观察' in r.get('text','') for r in rows)
    assert not {'新建终端','关闭终端','回车','Ctrl+C'}.intersection(labels())
    act('返回')
    wait_for('检查结果')
    print('Terminal: 2 tabs and read-only session, no key, write or close controls',flush=True)
    tools('后台工作')
    wait_for('等待处理 · QA build task','qa-task')
    back()
    tools('子代理')
    act('Remote parent fixture')
    wait_for('关联环境 · 只读','Linked session fixture')
    act('全屏')
    wait_for('还原','Linked session fixture')
    act('还原')
    act('‹')
    wait_for('子代理')
    back()
    print('Background jobs and read-only remote thread: load, resize, return to owning thread',flush=True)
    tools('交接会话')
    wait_for('QA laptop')
    act('QA laptop')
    wait_for('返回','确认')
    act('返回')
    back()
    tools('访客共享')
    wait_for('创建访客链接')
    act('创建访客链接')
    wait_for('确认','返回')
    act('返回')
    back()
    print('Handoff target and guest invitation: check the confirmation, cancel, return',flush=True)
    tools('工作空间')
    wait_for('选择文件夹','不使用项目继续')
    act('选择文件夹')
    wait_for('使用当前目录')
    act('‹')
    wait_for('不使用项目继续')
    back()
    print('Workspace folder selection returned without switching projects',flush=True)
    tools('加入分组')
    wait_for('跨项目联调','移动开发')
    # Local paired QA only. Check the actual response is reflected by the sidebar after regrouping.
    act('移动开发')
    wait_for('检查结果')
    tools('加入分组')
    wait_for('跨项目联调')
    assert '移动开发' in labels()
    act('跨项目联调')
    wait_for('检查结果')
    print('Group selected, switched, then returned to prior group',flush=True)

if __name__=='__main__':
    run()
