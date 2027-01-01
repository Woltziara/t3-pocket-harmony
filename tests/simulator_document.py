"""Synthetic document container. Only the loopback QA fixture supports these tool calls."""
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
    click_key('app-reload')
    time.sleep(.85)
    wait_for('qa.tools · view','允许读取资源')
    click_key('app-read-resources')
    wait_for('运行工具 qa-edit','允许运行','拒绝')
    act('允许运行')
    wait_for('更新当前对话的模型上下文','允许更新','拒绝')
    act('允许更新')
    wait_for('运行工具 qa-complete','允许运行','拒绝')
    act('拒绝')
    print('MCP QA: synthetic resource read, tool execution, context update and follow-up refusal',flush=True)
    act('‹')
    wait_for('QA tool response')
    print('MCP QA: reload and exit to the timeline after synthetic requests',flush=True)

if __name__=='__main__':
    main()
