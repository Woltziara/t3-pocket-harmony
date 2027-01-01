"""Local isolated queue. Open and discard, never dispatch a command."""
from simulator_smoke import wait_for, act, bundle, dump, device
from simulator_workspace import click_key

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','QA isolated queue')
    from simulator_deeplinks import launch
    launch('t3-thread://v2/fixture-studio/qa-queue')
    wait_for('QA queue owner')
    rows=dump()
    if any(n.get('text')=='放弃修改' for n in rows):
        assert any(n.get('key')=='queue-editor' and n.get('text')=='QA queued fixture' for n in rows)
        act('放弃修改')
    if not any(n.get('text')=='收起队列 · 1' for n in dump()):
        act('查看队列 · 1')
    rows=wait_for('编辑','开始','取消')
    assert any('QA queued fixture' in row.get('text','') for row in rows)
    click_key('queue-edit-qa-run')
    rows=wait_for('放弃修改','保存修改')
    assert any(n.get('key')=='queue-editor' and n.get('text')=='QA queued fixture' for n in rows)
    print('Queue QA: held row opened with the original queued text',flush=True)
    click_key('queue-model-qa-run')
    wait_for('恢复原模型')
    print('Queue QA: queued model menu offers restoring the original model',flush=True)
    device('shell','uitest','uiInput','keyEvent','Back')
    act('放弃修改')
    wait_for('编辑','开始','取消')
    act('收起队列 · 1')
    click_key('composer-model')
    wait_for('查找模型')
    print('Queue QA: discard returned to the queue and composer model picker opened',flush=True)

if __name__=='__main__':
    main()
