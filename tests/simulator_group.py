"""Open, inspect, and cancel editing of a fixture group. No writes."""
from simulator_smoke import dump, act, wait_for, bundle, device
from simulator_workspace import click_key

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    click_key('edit-thread-group-group-example')
    act('编辑分组')
    rows=wait_for('保存分组','解散分组','跨项目联调')
    assert any(row.get('type')=='TextInput' and row.get('text')=='跨项目联调' for row in rows)
    act('‹')
    wait_for('修复周报导出','跨项目联调')
    print('Groups QA: editor opened, current name and dissolve controls checked, exit without saving',flush=True)

if __name__=='__main__':
    main()
