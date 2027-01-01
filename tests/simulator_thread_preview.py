"""HarmonyOS QA only. Requires thread_preview_fixture.py and an already-paired isolated simulator."""
import re
import time
from simulator_smoke import act,bundle,device,dump,wait_for
from simulator_workspace import click_key

def texts(items):
    return {row.get(field,'') for row in items for field in ('text','hint','accessibilityText')}

def frame():
    for _ in range(20):
        rows=dump()
        mounted=next((row for row in rows if row.get('key')=='thread-preview-frame'),None)
        if mounted and len(bounds(mounted))==4:
            l,t,r,b=bounds(mounted)
            if r>l and b>t and mounted.get('visible')!='false':return rows
        time.sleep(.4)
    raise AssertionError('Fixture frame not mounted: '+', '.join(sorted(value for value in texts(rows) if value)[:12]))

def bounds(row):
    return list(map(int,re.findall(r'-?\d+',row.get('bounds',''))))

def open_actions():
    wait_for('检查结果')
    for _ in range(15):
        rows=dump()
        item=next((row for row in rows if row.get('key')=='thread-actions-open'),None)
        if not item:
            files=next((row for row in rows if row.get('key')=='project-files'),None)
            if files and len(bounds(files))==4:
                left,top,right,bottom=bounds(files)
                arrows=[row for row in rows if row.get('text')=='⌄' and len(bounds(row))==4 and
                        500<bounds(row)[0]<left and top<=(bounds(row)[1]+bounds(row)[3])//2<=bottom]
                if arrows:item=min(arrows,key=lambda row:bounds(row)[0])
        if item and item.get('enabled')!='false' and len(bounds(item))==4:
            l,t,r,b=bounds(item)
            device('shell','uitest','uiInput','click',str((l+r)//2),str((t+b)//2))
            time.sleep(.45)
            return
        time.sleep(.4)
    raise AssertionError('Thread actions unavailable near project-files')

def icon(label, alternate=None):
    keys={'刷新页面':'reload','上一页':'back','旋转画面':'rotate','关闭预览':'exit','选择预览':'select',
          '交回控制权':'release','接管当前标签':'take'}
    for _ in range(15):
        rows=dump()
        row=next((item for item in rows if item.get('key')=='viewer-'+keys[label]),None)
        if not row:row=next((item for item in rows if item.get('key')=='viewer-'+label),None)
        if not row and alternate:
            row=next((item for item in rows if item.get('key')=='viewer-'+alternate),None)
        if not row:row=next((item for item in rows if item.get('text')==label),None)
        if row and row.get('enabled')!='false' and len(bounds(row))==4:
            left,top,right,bottom=bounds(row)
            device('shell','uitest','uiInput','click',str((left+right)//2),str((top+bottom)//2))
            time.sleep(.5)
            return
        time.sleep(.3)
    actions=[(row.get('key'),row.get('enabled'),row.get('bounds')) for row in rows if str(row.get('key','')).startswith('viewer-')]
    raise AssertionError('Viewer action unavailable '+label+' keys/enabled/bounds='+str(actions))

def menu(label):
    open_actions()
    act(label)
    wait_for(label)

def check_back():
    icon('关闭预览')
    wait_for('检查结果')

def reveal(selection):
    # ArkUI may place menu labels inside a scrollable sidebar.
    for _ in range(5):
        rows=dump()
        found=next((row for row in rows if row.get('key')==selection),None)
        if found and int(re.findall(r'-?\d+',found['bounds'])[3]) <= 2090:
            click_key(selection)
            return
        device('shell','uitest','uiInput','swipe','2500','1680','2500','1040','720')
        time.sleep(.36)
    raise AssertionError(selection)

def thread_previews():
    # Reset only project-specific browser history inside our loopback fixture.
    import urllib.request
    opener=urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(urllib.request.Request('http://127.0.0.1:45820/qa/reset-browser',data=b''),timeout=3) as response:
        assert response.status==200
    menu('浏览器预览')
    rows=wait_for('标签 2','可操作','https://fixture.invalid/new')
    frame()
    if any(i.get('key')=='viewer-expand' for i in dump()):
        def preview_width():
            rows=wait_for('https://fixture.invalid/new')
            box=bounds(next(n for n in rows if n.get('key')=='thread-preview-frame'))
            return box[2]-box[0]
        before=preview_width()
        click_key('viewer-expand')
        assert preview_width()>before
        click_key('viewer-expand')
        assert abs(preview_width()-before)<=2
        print('Inspector: expanded and restored the same tab and frame width',flush=True)
    icon('刷新页面','打开网页')
    wait_for('https://fixture.invalid/reloaded','可操作','另存为','暂不保存')
    click_key('viewer-dismiss-download')
    time.sleep(.5)
    assert not any(row.get('key')=='viewer-save-download' for row in dump())
    print('Browser download: metadata offered and dismissed without writing',flush=True)
    icon('上一页')
    wait_for('https://fixture.invalid/previous','可操作')
    icon('选择预览')
    rows=wait_for('QA old')
    assert all(not value.endswith('other') for value in texts(rows))
    act('QA old')
    wait_for('https://fixture.invalid/old','可操作')
    frame()
    icon('交回控制权')
    wait_for('正在观看')
    icon('接管当前标签')
    wait_for('可操作')
    print('Browser: filtered 2 tabs, latest, refresh, history, switch, release and take control.',flush=True)
    check_back()
    from simulator_device_stream import run as device_stream
    device_stream()
    menu('本地预览')
    wait_for('服务 1','localhost:5173')
    act('localhost:5173')
    wait_for('Loopback fixture','Tunnel script ready','QA next page')
    act('QA next page')
    wait_for('QA tunnel next','http://localhost:5173/next')
    icon('上一页')
    wait_for('Tunnel script ready','http://localhost:5173/')
    icon('刷新页面','打开网页')
    wait_for('Tunnel script ready','http://localhost:5173/')
    print('Local: isolated ArkWeb loads a script via a second Studio socket, navigates, goes back and reloads.',flush=True)
    check_back()

def files():
    click_key('project-files')
    wait_for('src','sample-0.txt')
    if not any(row.get('key')=='file:src/fixture.txt' for row in dump()): click_key('file:src')
    wait_for('fixture.txt','preview.html','book.epub')
    click_key('file:src/preview.html')
    rows=wait_for('QA HTML heading','Safe fixture body','源码')
    assert not any('hidden-script' in value or 'External frame' in value for value in texts(rows))
    click_key('file-toggle-view')
    rows=wait_for('预览','复制全文')
    assert any('<html>' in value and 'hidden-script' in value for value in texts(rows))
    click_key('file-toggle-view')
    wait_for('Safe fixture body','源码')
    act('‹')
    wait_for('book.epub')
    click_key('file:src/book.epub')
    try:
        rows=wait_for('1 / 2','QA first chapter','下一章')
    except AssertionError as error:
        rows=dump()
        markers=[v for v in texts(rows) if v and (v.startswith(('电子书打开失败','无法读取本章节','无法打开预览')) or v in
                  ('源码','预览','未找到可显示的正文','QA first chapter','1 / 2','下一章','重新加载','正文预览 · 已停用脚本和外部资源'))]
        raise AssertionError('EPUB stage: '+str(sorted(markers))) from error
    assert not any('hidden-script' in value for value in texts(rows))
    act('下一章')
    wait_for('2 / 2','QA second chapter','Second body')
    act('上一章')
    wait_for('1 / 2','QA first chapter')
    act('‹')
    wait_for('invalid.epub')
    click_key('file:src/invalid.epub')
    wait_for('重新加载')
    click_key('book-retry')
    wait_for('重新加载')
    act('‹')
    wait_for('anchor.md')
    click_key('file:src/anchor.md')
    click_key('file-toggle-view')
    act('Jump to 88')
    rows=wait_for('第 88 行  ·  line-88')
    location=next(item for item in rows if item.get('key')=='workspace-highlighted-line')
    assert 0<int(re.findall(r'-?\d+',location['bounds'])[1])<2070
    act('‹')
    wait_for('Link fixture','源码')
    act('‹')
    wait_for('silent.wav')
    click_key('file:src/silent.wav')
    wait_for('音频已就绪')
    act('‹')
    wait_for('fixture.txt')
    print('Files: HTML source toggle, EPUB spine and invalid archive, anchor offsets and restored view, audio prepared.',flush=True)

def main():
    device('shell','aa','start','-a','EntryAbility','-b',bundle)
    wait_for('跨项目联调','周会摘要','修复周报导出')
    act('修复周报导出')
    wait_for('检查结果')
    thread_previews()
    files()

if __name__=='__main__':
    main()

# With --attachments in the fixture, run separately against the isolated, selected conversation:
# python3 -c "from simulator_thread_preview import attachments; attachments()" from tests/.
def attachments():
    wait_for('预览 · preview-a.png')
    act('预览 · preview-a.png')
    wait_for('上一张','下一张','1 / 2','preview-a.png')
    print('Document QA: gallery opened with 2 images',flush=True)
    act('下一张')
    wait_for('2 / 2','preview-b.png')
    act('上一张')
    wait_for('1 / 2','preview-a.png')
    act('关闭')
    wait_for('语音 · 0:08')
    act('语音 · 0:08')
    wait_for('Voice.wav','播放')
    click_key('attachment-audio-toggle')
    wait_for('暂停')
    print('Document QA: voice playback changed from play to pause',flush=True)
    act('关闭')
    wait_for('预览 · book.epub')
    act('预览 · book.epub')
    wait_for('1 / 2','QA first chapter')
    act('下一章')
    wait_for('2 / 2','QA second chapter')
    act('关闭')
    wait_for('预览 · book.epub')
    print('Attachments: message-scoped gallery, in-memory playback and EPUB without saving.',flush=True)
