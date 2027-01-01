"""Reach the public header menus on the fixture thread; do not send input."""
from simulator_smoke import wait_for,bundle,act,dump
from simulator_workspace import click_key
from simulator_deeplinks import launch

if __name__=='__main__':
    assert bundle.endswith('qa')
    wait_for('修复周报导出')
    launch('t3-thread://v2/fixture-studio/qa-report')
    wait_for('Open guide')
    click_key('composer-model')
    wait_for('查找模型')
    print('Composer QA: model sheet opened through the active conversation',flush=True)
