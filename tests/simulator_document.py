"""Synthetic document container. Do not grant access to resources or run tools."""
from simulator_smoke import act, wait_for, bundle, device, dump
from simulator_workspace import click_key
import time

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','QA isolated tool')
    act('QA isolated tool')
    wait_for('QA tool response')
    if not any(n.get('key')=='app-tool-view' for n in dump()):
        for row in dump():
            if '工具调用' in row.get('text','') or 'qa.tools.view' in row.get('text',''):
                act(row['text'])
                break
    click_key('app-tool-view')
    wait_for('qa.tools · view','重新加载','允许读取资源')
    time.sleep(1.5)
    nodes=dump()
    assert not any('无法验证此工具文档' in n.get('text','') for n in nodes)
    print('MCP QA: isolated viewer launched for the tool and expanded the fixture',flush=True)
    act('重新加载')
    time.sleep(.85)
    wait_for('qa.tools · view','允许读取资源')
    act('‹')
    wait_for('QA tool response')
    print('MCP QA: reload and exit to the timeline without granting resource access',flush=True)

if __name__=='__main__':
    main()
