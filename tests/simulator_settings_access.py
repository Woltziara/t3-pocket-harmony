"""Read-only checks for the QA guard paths in tests/mock.ts. Requires a paired simulator."""
from simulator_settings_studio import protect, tap_label, page, expect, root, back
from simulator_smoke import act, wait_for, dump

def denied(path):
    page(path)
    expect('修改授权权限',fragment=True)
    expect('重新检查权限')
    dangerous={'创建链接','确认关联','显示配对二维码','撤销此链接','验证并读取 PR'}
    assert not any(n.get('text') in dangerous and n.get('enabled')!='false' for n in dump())
    print('Settings QA: access denied, no write control available · '+path,flush=True)

def main():
    protect()
    tap_label('PR 路由')
    page('environments/routing')
    expect('关闭',fragment=True)
    assert any('关闭' in (n.get('text') or '') and '✓' in (n.get('text') or '') for n in dump())
    expect('只读 PR')
    expect('可读及操作')
    assert not any(n.get('text') == '验证并读取 PR' for n in dump())
    print('Settings QA: PR routing defaults to off; no remote PR request.',flush=True)
    back('environments')
    tap_label('关联环境')
    page('environments/linked')
    expect('QA peer')
    tap_label('添加关联环境')
    denied('environments/linked/add')
    root('environments/linked/add')
    tap_label('共享')
    page('access')
    tap_label('新建配对链接')
    denied('access/pair')
    root('access/pair')
    act('‹')
    wait_for('修复周报导出')
    print('Settings QA: scoped read-only actions and return passed.',flush=True)

if __name__=='__main__':
    main()
