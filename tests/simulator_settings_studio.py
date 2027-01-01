"""Expanded QA simulator paired with tests/mock.ts. Reads only. No screenshots."""
import re
import sys
import time
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from simulator_smoke import act, wait_for, dump, bundle, device, target
from simulator_workspace import click_key

# Scope the test to the dedicated development target and the synthetic environment.
# Never log a UI tree: origins, development paths and credential fields can be present.
def protect():
    if bundle != 'com.oscarwoltz.t3pocketqa' or target not in ('127.0.0.1:5555','127.0.0.1:15555'):
        raise SystemExit('Requires the loopback QA bundle.')
    wait_for('修复周报导出')
    click_key('nav-设置')
    wait_for('搜索设置','环境','通用')
    tap_label('环境')
    expect('Isolated fixture · ',fragment=True)
    expect(' · 协议 2',fragment=True)
    expect('更新连接')
    expect('解除本机配对')
    print('Settings QA: synthetic Studio identity and pairing actions visible.',flush=True)


def bounds(node):
    numbers = list(map(int,re.findall(r'-?\d+',node.get('bounds',''))))
    if len(numbers)!=4 or numbers[0]>=numbers[2] or numbers[1]>=numbers[3]:
        return None
    return numbers


def lookup(label, move=True, fragment=False):
    direction = 1
    last = None
    for attempt in range(16):
        nodes = dump()
        outer = next((n for n in nodes if (n.get('key') or '').startswith('settings-') and bounds(n)),None)
        if not outer:
            time.sleep(.25)
            continue
        x0,y0,x1,y1=bounds(outer)
        for node in nodes:
            if node.get('visible')=='false' or not bounds(node):
                continue
            labels=[str(node.get(k) or '') for k in ('text','accessibilityText','hint')]
            if not any(label in value if fragment else label == value for value in labels):
                continue
            left,top,right,bottom=bounds(node)
            if x0 < (left+right)//2 < x1 and y0 < (top+bottom)//2 < y1:
                return node
            direction = 1 if top>=y1 else -1
        if move and attempt in (2,4,6,8,10,12,14):
            visible=tuple((n.get('text'),n.get('bounds')) for n in nodes if n.get('visible')!='false')
            if visible == last:
                direction *= -1
            last = visible
            x=str((x0+x1)//2)
            a,b = str(y0+(y1-y0)*3//4),str(y0+(y1-y0)//3)
            if direction<0:
                a,b=b,a
            device('shell','uitest','uiInput','swipe',x,a,x,b,'600')
        time.sleep(.3)
    raise AssertionError('Missing visible settings control: '+label)


def expect(label, fragment=False):
    return lookup(label,fragment=fragment)


def tap_label(label):
    node=lookup(label)
    assert node.get('enabled')!='false', label
    l,t,r,b=bounds(node)
    device('shell','uitest','uiInput','click',str((l+r)//2),str((t+b)//2))
    time.sleep(.45)


def details(title):
    # UI test exposes custom accessibilityText only in some images. The native
    # button is on the right of the title and status, centered on the same row.
    label = expect(title)
    left,top,right,bottom=bounds(label)
    options=[]
    for node in dump():
        if node.get('visible')=='false' or not bounds(node):
            continue
        if node.get('accessibilityText') == title+'，详情':
            options=[(0,node)]
            break
        l,t,r,b=bounds(node)
        if node.get('text') != '详情' or node.get('enabled')=='false':
            continue
        # The label column consumes the remaining row width. The button can sit
        # below the title center when its status takes a second line.
        if l >= left and abs(t+b-top-bottom) <= max(2*(bottom-top),2*(b-t)):
            options.append((abs(t+b-top-bottom),node))
    if not options:
        raise AssertionError('Missing detail button beside '+title)
    target=min(options,key=lambda item:item[0])[1]
    l,t,r,b=bounds(target)
    device('shell','uitest','uiInput','click',str((l+r)//2),str((t+b)//2))
    time.sleep(.5)


def page(key):
    for _ in range(15):
        if any(n.get('key') == 'settings-'+key for n in dump()):
            return
        time.sleep(.25)
    raise AssertionError('Missing settings page '+key)


def back(destination):
    act('‹')
    page(destination)


def visit(path,labels,expected):
    keys=path.split('/')
    for idx,label in enumerate(labels):
        tap_label(label)
        page('/'.join(keys[:idx+1]))
    for name in expected:
        expect(name)
    print('Settings QA: '+path+' · '+', '.join(expected),flush=True)


def root(path):
    parts=path.split('/')
    for index in range(len(parts)-1,-1,-1):
        back('/'.join(parts[:index]))


def main():
    protect()
    tap_label('连接诊断')
    page('environments/status')
    expect('Isolated fixture')
    tap_label('重新检查连接')
    expect('身份已核对',fragment=True)
    expect('会话读取 · 允许',fragment=True)
    back('environments')
    tap_label('关联环境')
    page('environments/linked')
    expect('QA peer')
    details('QA peer')
    expect('代理访问 · read-only')
    print('Settings QA: environment probe and linked environment details.',flush=True)
    root('environments/linked')
    visit('access/permissions',['共享','我的权限'],['查看授权','已授权','未授权'])
    back('access')
    tap_label('已授权客户端')
    page('access/clients')
    expect('QA tablet · 当前设备')
    expect('QA pending')
    root('access/clients')
    visit('code/hosts',['源代码管理与问题','托管服务与版本控制'],['QA Git','QA github'])
    details('QA github')
    expect('站点 · fixture.invalid')
    expect('账号 · qa-user')
    back('code')
    tap_label('问题跟踪器')
    page('code/issues')
    expect('QA tracker')
    details('QA tracker')
    expect('Fixture board')
    back('code')
    tap_label('写作模型')
    page('code/models')
    expect('提交和 PR 文案')
    expect('评审指南')
    root('code/models')
    visit('providers/models',['提供商','模型目录'],['Fixture model','QA mini'])
    details('QA mini')
    expect('ID · qa-mini')
    back('providers')
    tap_label('文本生成器')
    page('providers/text')
    details('QA text generator')
    tap_label('查看模型')
    expect('Fixture writer')
    back('providers')
    tap_label('账号与环境')
    page('providers/environments')
    details('Fixture')
    tap_label('差旅助手')
    expect('QA history one')
    tap_label('加载更多会话')
    expect('QA history two')
    root('providers/environments')
    cases=[
      ('worktrees',['工作树'],['/fixture/worktrees']),
      ('tools/servers',['工具','服务器详情'],['QA gateway']),
      ('labs',['实验室'],['会话分组','后台压缩上下文']),
      ('maintenance',['维护'],['代理运行时防止睡眠']),
      ('voice/advanced/models',['语音','高级','转录模型'],['QA speech model']),
      ('about/diagnostics/trace',['关于','诊断','追踪统计'],['记录数量','81','解析错误'])
    ]
    for path,labels,expected in cases:
        visit(path,labels,expected)
        root(path)
    visit('general',['通用'],['按仓库分组','按仓库内路径分组','各工作区独立显示','语言'])
    expect('个项目组',fragment=True)
    root('general')
    visit('navigation',['导航标签'],['问题','PR','用量','重置导航标签'])
    assert not any(n.get('text') in ('↑','↓') for n in dump() if n.get('visible')!='false')
    root('navigation')
    act('‹')
    wait_for('修复周报导出')
    print('Settings QA: isolated settings reads and navigation back to threads passed.',flush=True)


if __name__ == '__main__':
    main()
