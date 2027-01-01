"""Run on the selected isolated conversation with --device-stream in the loopback QA mock."""
import json
from pathlib import Path
import subprocess
import tempfile
import time
from urllib.request import build_opener, ProxyHandler

from simulator_thread_preview import act, bounds, check_back, device, dump, icon, menu, texts, wait_for
from simulator_workspace import click_key


def state():
    with build_opener(ProxyHandler({})).open('http://127.0.0.1:45820/qa/device-stream-state', timeout=2) as response:
        return json.load(response)


def until(check, label):
    for _ in range(35):
        current=state()
        if check(current):
            return current
        time.sleep(.2)
    raise AssertionError((label,current))


def live(host):
    until(lambda s:s[host]==1 and s['emu' if host=='sim' else 'sim']==0 and
          (host=='emu' or s['video']>=1), 'wrong active host')
    for _ in range(22):
        rows=dump()
        if '实时 · 可操作' in texts(rows):
            touch=next((row for row in rows if row.get('key')=='device-touch'),None)
            if touch and len(bounds(touch))==4:
                return bounds(touch)
        time.sleep(.4)
    raise AssertionError(('video or input not ready',[text for text in texts(rows) if text and
                          any(label in text for label in ['视频','实时','截图','解码','输入','权限','设备','控制'])]))


def point(rect,sideways,x,y):
    l,t,r,b=rect
    ratio=288/160 if sideways else 160/288
    width=min(r-l,(b-t)*ratio)
    return round((l+r)/2+(x-.5)*width), round((t+b)/2+(y-.5)*width/ratio)


def pixels(rect,sideways,colors):
    # Sample the actual displayed pixels, independently of the stream's own status.
    a=point(rect,sideways,.25,.5) if sideways else point(rect,False,.5,.25)
    b=point(rect,sideways,.75,.5) if sideways else point(rect,False,.5,.75)
    with tempfile.TemporaryDirectory() as folder:
        local=Path(folder)/'device.jpeg'
        remote='/data/local/tmp/t3-qa-device-stream.jpeg'
        try:
            device('shell','snapshot_display','-f',remote)
            device('file','recv',remote,str(local))
        finally:
            device('shell','rm','-f',remote)
        for (x,y),color in zip([a,b],colors):
            sample=subprocess.check_output(['ffmpeg','-loglevel','error','-i',str(local),'-vf',
                f'crop=8:8:{x-4}:{y-4},scale=1:1','-frames:v','1','-pix_fmt','rgb24','-f','rawvideo','-'])
            assert len(sample)==3 and all(abs(channel-wanted)<85 for channel,wanted in zip(sample,color)), (
                'unexpected device pixels',x,y,list(sample),color)
    print('Painted pixels match',colors,flush=True)


def press(rect,host,sideways=False):
    x,y=point(rect,sideways,.25,.5)
    before=len(state()['events'])
    device('shell','uitest','uiInput','click',str(x),str(y))
    ios=host=='qa-a'
    end='end' if ios else 'up'
    result=until(lambda s:any(e.get('phase')==end and e['host']==host for e in s['events'][before:]),
                 'missing input release')
    events=result['events'][before:]
    assert all(e['host']==host for e in events),events
    assert events[0]['phase']==('begin' if ios else 'down') and events[-1]['phase']==end,events
    px,py=(.5,.75) if sideways else (.25,.5)
    assert all(abs(e['x']-px)<.04 and abs(e['y']-py)<.04 for e in events),events
    print(host,'touch acknowledged',events[-1],flush=True)


def run():
    initial=state()
    assert initial['emu']==initial['sim']==0, 'Close any existing isolated device viewer first'
    menu('设备预览')
    wait_for('设备 2')
    rect=live('sim')
    red,blue=(255,0,0),(0,0,255)
    pixels(rect,False,[red,blue])
    before=len(state()['events'])
    click_key('device-rotate')
    until(lambda s:any(e.get('orientation')=='landscape_left' and e['host']=='qa-a' and e['tag']==7
                       for e in s['events'][before:]),'missing simulator orientation')
    time.sleep(.8)
    rect=live('sim')
    pixels(rect,True,[blue,red])
    press(rect,'qa-a',True)
    icon('选择预览')
    rows=wait_for('QA Android · Beta')
    assert not any('hidden' in value for value in texts(rows))
    act('QA Android · Beta')
    rect=live('emu')
    pixels(rect,False,[(0,255,0),(255,0,255)])
    press(rect,'qa-b')
    icon('选择预览')
    wait_for('✓  QA Android · Beta','QA iOS · Alpha')
    act('QA iOS · Alpha')
    pixels(live('sim'),False,[red,blue])
    check_back()
    until(lambda s:s['sim']==s['emu']==0,'input not released on exit')
    print('PASS: two host routes, decoded H.264, rotation, touch, return and exit',flush=True)


if __name__=='__main__':
    run()
