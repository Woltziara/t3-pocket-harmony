"""Dedicated loopback QA build, tests/thread_preview_fixture.py --bubble. No message sends."""
import json
import time
from tempfile import TemporaryDirectory
from pathlib import Path
from simulator_smoke import bundle,device,device_layout,wait_for,dump
from simulator_fold import bounds,fold
from simulator_deeplinks import launch

def inspect_messages():
    with TemporaryDirectory() as folder:
        local=Path(folder)/'geometry.json'
        device('shell','uitest','dumpLayout','-p',device_layout)
        device('file','recv',device_layout,str(local))
        root=json.loads(local.read_text())
    def visit(node,stack):
        a=node['attributes']
        if a.get('type')=='Text' and (a.get('text','').startswith('请核对上个月的数据') or a.get('text','').startswith('QA-flow')):
            parents=[p for p in stack if p['type']=='Row']
            assert parents
            box=stack[stack.index(parents[-1])+2]
            assert box['type']=='Column'
            yield a,box,parents[-1]
        for c in node.get('children',[]):
            yield from visit(c,stack+[a])
    return list(visit(root,[]))

def verify(mode):
    fold(mode)
    wait_for('修复周报导出')
    for _ in range(8):
        rows=inspect_messages()
        if len(rows)==2 and max(bounds(box)[3] for _,box,_ in rows)>1470:
            device('shell','uitest','uiInput','swipe','1750','1311','1750','1100','600')
            time.sleep(.5)
            continue
        if len(rows)==2 and all(bounds(i)[1]>=bounds(b)[1] for i,b,_ in rows):
            break
        composer=next(i for i in dump() if i.get('key') in ('composer-input','composer-preview'))
        left,top,end,_=bounds(composer)
        x=str((left+end)//2)
        # Move toward older rows until the long user message is on screen.
        above=any(i['text'].startswith('QA-flow') for i,_,_ in rows)
        y0,y1=(top-120,500) if above else (500,top-120)
        device('shell','uitest','uiInput','swipe',x,str(y0),x,str(y1),'760')
        time.sleep(.7)
    else:
        raise AssertionError('Both QA messages must be fully visible: '+mode)
    assert {r[0]['text'][:2] for r in rows}=={'请核','QA'}
    footers=[i for i in dump() if i.get('key')=='user-message-footer']
    widths=[]
    for item,bubble,row in rows:
        x,y,right,bottom=bounds(item)
        l,t,r,b=bounds(bubble)
        start,_,end,_=bounds(row)
        assert start<=l<x<right<r<=end and t<y<bottom<=b
        assert abs(x-l-(r-right))<=2, (mode,'padding',x-l,r-right)
        assert r-l <= .85*(end-start)+2
        footer=min((bounds(f) for f in footers if bounds(f)[1]>=b-1),default=None,key=lambda f:f[1])
        assert footer and 0<=footer[1]-b<=14 and abs(footer[2]-r)<=2,(mode,'footer',b,footer)
        assert 0 < b-bottom <= 45,(mode,'bottom padding',b-bottom)
        widths.append((len(item['text']),r-l,bottom-y))
    small,large=sorted(widths)
    assert small[1]<large[1] and small[2]<large[2],(mode,widths)
    print('Bubble QA:',mode,small,large,flush=True)

if __name__=='__main__':
    assert bundle.endswith('qa')
    launch('t3-thread://v2/fixture-studio/qa-report')
    wait_for('修复周报导出')
    try:
        for state in ('triple','double','single'):
            verify(state)
    finally:
        fold('triple')
