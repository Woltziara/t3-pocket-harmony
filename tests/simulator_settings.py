"""Run on an expanded QA simulator after synthetic pairing, from the thread list."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'tests'))
from simulator_smoke import act, wait_for, dump, bundle, device

def main():
    # Do not drive the ordinary bundle, send work, or accept a default project from a real Studio.
    assert bundle == 'com.oscarwoltz.t3pocketqa'
    from simulator_workspace import click_key
    wait_for('修复周报导出')
    click_key('nav-设置')
    wait_for('搜索设置', '环境', '通用')
    act('导航标签')
    wait_for('重置导航标签','问题','PR','用量')
    assert not any(n.get('text') in ('↑','↓') for n in dump() if n.get('visible')!='false')
    act('‹')
    wait_for('搜索设置','环境')
    # Navigation holds the previous scroll position. Use the scroll container instead of
    # assuming all settings fit above the fold on this target.
    import re
    import time
    for _ in range(6):
        nodes = dump()
        if any(item.get('text') == '定时任务' and item.get('visible','true') != 'false' for item in nodes):
            break
        outer = next(item for item in nodes if item.get('key') == 'settings-')
        x0,y0,x1,y1 = map(int,re.findall(r'-?\d+',outer['bounds']))
        mid = str((x0+x1)//2)
        device('shell','uitest','uiInput','swipe',mid,str(y0+(y1-y0)*3//4),mid,str(y0+(y1-y0)//3),'600')
        time.sleep(.5)
    wait_for('定时任务')
    act('定时任务')
    wait_for('新建任务','Fixture daily report')
    act('Fixture daily report')
    wait_for('‹ 返回任务列表','目标 · 新会话','模型 · gpt-5.4','固定时间')
    act('模型 · gpt-5.4')
    wait_for('‹ 返回编辑器','codex · gpt-5.4')
    act('‹ 返回编辑器')
    act('工作树 · 选择基准分支')
    wait_for('main','feature/calendar')
    act('feature/calendar')
    wait_for('工作树 · feature/calendar')
    act('目标 · 新会话')
    wait_for('新会话','‹ 返回编辑器')
    act('‹ 返回编辑器')
    act('‹ 返回任务列表')
    wait_for('放弃修改？','继续编辑','放弃')
    act('放弃')
    wait_for('Fixture daily report','新建任务')
    act('新建任务')
    wait_for('目标 · 新会话','间隔','固定时间')
    act('‹ 返回任务列表')
    wait_for('Fixture daily report','新建任务')
    act('‹')
    wait_for('设置','‹')
    act('‹')
    wait_for('修复周报导出')
    print('Settings QA: loopback task list, model picker, branch choice, thread picker, discard, new draft, exit.')

if __name__ == '__main__':
    main()
