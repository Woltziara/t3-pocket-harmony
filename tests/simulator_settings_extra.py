"""Read-only coverage of nested settings and mock session scope rows."""
from simulator_settings_more import run_checks
from simulator_settings_studio import protect, back, visit, root, expect, details, bounds
from simulator_smoke import dump, act, wait_for


def check_scope(scope, title, state):
    # Match the status to its own row: both granted and denied are present.
    expect(title)
    nodes = dump()
    row = next((n for n in nodes if n.get('key') == 'scope-' + scope and bounds(n)), None)
    assert row, 'Missing permission row ' + scope
    left, top, right, bottom = bounds(row)
    labels = set()
    for node in nodes:
        if node.get('visible') == 'false' or not bounds(node):
            continue
        l, t, r, b = bounds(node)
        if left <= (l+r)//2 < right and top <= (t+b)//2 < bottom:
            labels.add(node.get('text'))
    assert title in labels and labels.intersection({'已授权', '未授权'}) == {state}, scope
    print('Settings QA:', scope, title, state, flush=True)


def main():
    protect()
    back('')
    visit('access/permissions', ['共享', '我的权限'], ['查看授权', '已授权', '未授权'])
    check_scope('orchestration:read', '查看会话', '已授权')
    check_scope('orchestration:operate', '操作会话', '已授权')
    check_scope('settings:write', '修改设置', '已授权')
    check_scope('filesystem:read', '读取文件', '已授权')
    check_scope('filesystem:write', '写入文件', '未授权')
    check_scope('access:read', '查看授权', '已授权')
    check_scope('access:write', '修改授权', '未授权')
    root('access/permissions')
    visit('projects', ['项目'], ['搜索项目或目录', '差旅助手'])
    details('差旅助手')
    expect('/fixture/0')
    expect('默认模型 · gpt-5.4')
    expect('已载入的会话 · ', fragment=True)
    expect('出差行程卡片')
    root('projects')
    act('‹')
    wait_for('修复周报导出')
    run_checks([
        ('appearance/rows', ['外观', '会话行'], ['预览', '最小行高', '52 vp', '64 vp', '76 vp']),
        ('threads/server', ['会话', '环境会话偏好'], ['默认模型', '备用模型', '文本生成', '新会话的执行权限']),
        ('tasks', ['工作流'], ['查看工作流运行']),
        ('voice/advanced', ['语音', '高级'], ['当前转录模型', '硬件加速', '转录模型']),
        ('providers', ['提供商'], ['刷新 Studio 模型与命令', '账号与环境', '模型目录', '文本生成器']),
        ('about/diagnostics', ['关于', '诊断'], ['Mac Studio', '追踪统计']),
        ('about/licenses', ['关于', '开源许可'], ['T3 Code'])
    ])


if __name__ == '__main__':
    main()
