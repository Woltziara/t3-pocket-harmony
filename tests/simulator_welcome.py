"""Dedicated fresh QA bundle. Exercise the offline welcome screen without account or QR generation."""
from simulator_smoke import device,bundle,wait_for,dump,act
from simulator_workspace import click_key
import time

def main():
    assert bundle.endswith('qa')
    local=bundle+'welcome'
    assert local.endswith('qawelcome')
    device('shell','aa','start','-a','EntryAbility','-b',local)
    rows=wait_for('欢迎使用 T3 Pocket','扫描配对码','或粘贴 HTTPS 配对链接','分别输入地址和配对码')
    assert any(r.get('key')=='studio-scan' for r in rows)
    assert not any((row.get('text') or '').lower() in ['登录','sign in','log in'] for row in rows)
    print('Welcome QA: fresh bundle presents direct pairing, no account entry',flush=True)
    click_key('studio-form-mode')
    wait_for('Studio HTTPS 地址','配对码','粘贴完整链接')
    click_key('studio-form-mode')
    wait_for('扫描配对码','或粘贴 HTTPS 配对链接')
    print('Welcome QA: manual address and code returned to the full-link form',flush=True)
    device('shell','aa','force-stop',local)
    device('shell','aa','start','-a','EntryAbility','-b',bundle)
    wait_for('修复周报导出')

if __name__=='__main__':
    main()
