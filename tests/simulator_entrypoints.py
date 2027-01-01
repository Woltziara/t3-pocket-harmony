"""QA quick paths via semantic IDs. Synthetic test environment, no host mutations."""
from simulator_smoke import *
from simulator_workspace import click_key
import re
import time

def back():
    device('shell','uitest','uiInput','keyEvent','Back')
    time.sleep(.68)

def verify_context():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    act('修复周报导出')
    wait_for('检查结果','Open guide')
    assert any(n.get('key')=='thread-actions-open' for n in dump())

def report(text):
    print('Verified '+text,flush=True)

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    click_key('thread-filter-menu')
    act('工作流')
    act('Review fixture run')
    wait_for('Approve the fixture result?','check fixture')
    click_key('workflow-step-check fixture')
    wait_for('Fixture checked')
    back()
    wait_for('运行详情','check fixture')
    back()
    wait_for('工作流')
    back()
    wait_for('修复周报导出')
    report('WorkflowRun and WorkflowStep: caller, read-only detail and system Back')

if __name__=='__main__':
    main()
