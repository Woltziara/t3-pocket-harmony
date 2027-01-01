"""Same-environment subagent inspector, synthetic loopback fixture only."""
from simulator_smoke import wait_for, act, device, bundle, dump
from simulator_thread_actions import tools
from simulator_workspace import click_key

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    act('修复周报导出')
    wait_for('检查结果','Open guide')
    tools('子代理')
    act('QA child inspector')
    wait_for('当前环境','QA inspector detail','打开会话')
    click_key('inspector-fullscreen')
    wait_for('还原','QA inspector detail')
    device('shell','uitest','uiInput','keyEvent','Back')
    wait_for('全屏','QA inspector detail')
    act('‹')
    wait_for('子代理','QA child inspector')
    act('‹')
    wait_for('检查结果')
    print('Inspector QA: local agent maximized, system Back restored prior detail, list and owner',flush=True)

if __name__=='__main__':
    main()
