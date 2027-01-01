"""Loopback-only, dedicated T3 Pocket tri-fold fixture. No capture or message submission."""
import os
import re
import subprocess
import time
from pathlib import Path

from simulator_smoke import act, device, dump, wait_for, bundle
from simulator_workspace import click_key

emulator = Path(os.environ.get('DEVECO_HOME','/Applications/DevEco-Studio.app/Contents')) / 'tools/emulator/Emulator'
title = '修复周报导出'
draft = '目前进展如何？有哪些问题需要我决定？'


def bounds(row):
    return tuple(map(int,re.findall(r'-?\d+',row['bounds'])))


def fold(mode):
    subprocess.run([str(emulator), '-instance', 'T3 Pocket', '-foldedState', mode], check=True)
    time.sleep(.7)


def transition(mode, width, rail, sidebar, left):
    fold(mode)
    for _ in range(8):
        time.sleep(.65)
        rows = dump()
        keys = {r.get('key'): r for r in rows if r.get('key')}
        text = {r.get('text') for r in rows}
        field = keys.get('composer-preview') or keys.get('composer-input')
        if field and draft in text and title in text and ('nav-聊天' in keys) == rail and (
                'thread-search-open' in keys) == sidebar:
            x,y,end,bottom = bounds(field)
            if left <= x < end <= width and end > width - 600 and 112 <= y < bottom <= 2232:
                break
    else:
        raise AssertionError((mode, sorted(k for k in keys if k.startswith('nav-')),title in text,draft in text))
    for row in rows:
        if row.get('key') in ('nav-聊天','thread-search-open','project-files','composer-preview','composer-input'):
            x0,y0,x1,y1 = bounds(row)
            assert 0 <= x0 < x1 <= width and 112 <= y0 < y1 <= 2232, (mode,row.get('key'),row['bounds'])
    if mode == 'left-expanded-right-half-folded':
        assert bounds(keys['thread-search-open'])[2] <= 2100
        assert bounds(keys['project-files'])[0] >= 2228
    print(mode, 'draft and thread retained, editor bounds',bounds(field),flush=True)


def main():
    global draft
    device('shell','aa','start','-a','EntryAbility','-b',bundle)
    rows = wait_for(title)
    from simulator_deeplinks import launch
    launch('t3-thread://v2/fixture-studio/qa-report')
    wait_for('Open guide')
    current=next((row.get('text','') for row in dump() if row.get('key') in ('composer-preview','composer-input')), '')
    if current:
        assert draft in current or 'src/one.ts' in current
        draft=current
    if not current:
        act('＋')
        act('询问进度')
        wait_for(draft)
    try:
        transition('triple',3184,True,True,1200)
        transition('left-expanded-right-half-folded',3184,True,True,2228)
        transition('left-half-folded-right-expanded',3184,True,True,1200)
        transition('double',2048,True,False,207)
        transition('single',1008,False,False,0)
        transition('double',2048,True,False,207)
    finally:
        transition('triple',3184,True,True,1200)


    click_key('project-files')
    wait_for('src', 'sample-0.txt')
    click_key('file:src')
    click_key('file:src/fixture.txt')
    wait_for('Nested fixture content')
    try:
        for mode in ('double','single'):
            fold(mode)
            wait_for('Nested fixture content')
    finally:
        fold('triple')
    wait_for('Nested fixture content',title)
    act('‹')
    wait_for('fixture.txt')
    act('‹')
    wait_for(draft)
    print('Opened file, expansion state and draft survived folding')


if __name__ == '__main__':
    main()
