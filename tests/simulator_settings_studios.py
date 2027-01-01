"""Only inspect the synthetic Studio. Do not pair, save, disconnect, re-order or remove."""
from simulator_settings_studio import protect, tap_label, page, expect, root, back, bounds
from simulator_smoke import device, dump, act, wait_for

def main():
    protect()
    tap_label('环境详情')
    page('environments/detail')
    expect('当前连接')
    expect('置顶环境')
    expect('重新连接当前环境')
    tap_label('读取名称、图标与版本')
    expect('已连接 · Studio ',fragment=True)
    expect('Isolated fixture')
    expect('连接地址')
    print('Settings QA: synthetic Studio metadata read, no save or preference action.',flush=True)
    node=expect(' · 当前',fragment=True)
    assert 'https://' in (node.get('text') or ''), 'Current route must be HTTPS'
    l,t,r,b=bounds(node)
    device('shell','uitest','uiInput','click',str((l+r)//2),str((t+b)//2))
    page('environments/detail/route')
    expect('重新配对此地址')
    expect('添加或更换地址')
    expect('核对地址')
    expect('当前地址受保护',fragment=True)
    assert not any(n.get('text')=='移除此地址' and n.get('visible')!='false' for n in dump())
    print('Settings QA: current HTTPS route protected against removal, manual verification available.',flush=True)
    root('environments/detail/route')
    act('‹')
    wait_for('修复周报导出')

if __name__=='__main__':
    main()
