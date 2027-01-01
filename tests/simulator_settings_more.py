"""Read-only panels in the paired, loopback-only QA build."""
from simulator_settings_studio import protect, back, visit, root, bounds, dump, act, wait_for

def return_to_settings(path):
    # A missing intermediate label can leave the app several levels above the
    # intended destination. Only back out of a page we actually observed.
    parts = path.split('/')
    candidates = {'settings-' + '/'.join(parts[:i]) for i in range(len(parts)+1)}
    pages = {n.get('key') for n in dump()
             if n.get('key') in candidates and n.get('visible') != 'false' and bounds(n)}
    assert len(pages) == 1, 'Cannot identify settings parent for ' + path
    current = pages.pop()[len('settings-'):]
    if current:
        root(current)


def run_checks(checks):
    protect()
    back('')
    errors = []
    for path, titles, expected in checks:
        try:
            visit(path, titles, expected)
        except AssertionError as error:
            print('Panel QA failed', path, str(error)[:93], flush=True)
            errors.append(path)
            return_to_settings(path)
        else:
            root(path)
    act('‹')
    wait_for('修复周报导出')
    assert not errors, errors
    print('Read-only preference pages returned to threads', flush=True)


def main():
    checks=[
        ('appearance',['外观'],['跟随系统','浅色','深色']),
        ('rows',['会话行'],['预览','最小行高','52 vp','76 vp']),
        ('keyboard',['键盘'],['系统输入法','Return 键','换行','发送消息']),
        ('chat',['聊天偏好'],['排队，当前轮结束后发送','引导，立即补充当前任务']),
        ('diffs',['差异'],['默认折叠','默认展开']),
        ('general/language',['通用','语言'],['跟随系统','English']),
        ('threads',['会话'],['默认模型']),
        ('notifications',['通知'],['开启本机工作提醒']),
        ('about/storage',['关于','客户端存储'],['仅清除本环境的离线摘要','清除全部离线会话缓存']),
        ('about/legal',['关于','法律信息'],['T3 Code 法律信息']),
        ('about/licenses/t3',['关于','开源许可','T3 Code'],['T3 Code · MIT']),
        ('archive',['归档'],['查看归档会话'])
    ]
    run_checks(checks)


if __name__ == '__main__':
    main()
