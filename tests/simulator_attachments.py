"""Only a synthetic message inside the isolated preview fixture."""
from simulator_smoke import act, wait_for, bundle, device, dump
from simulator_thread_preview import attachments

if __name__=='__main__':
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    from simulator_deeplinks import launch
    launch('t3-thread://v2/fixture-studio/qa-report')
    if not any(row.get('text')=='预览 · preview-a.png' for row in dump()):
        wait_for('Open guide')
    device('shell','uitest','uiInput','swipe','2051','519','2051','1750','920')
    wait_for('预览 · preview-a.png','语音 · 0:08')
    attachments()
