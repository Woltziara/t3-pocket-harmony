"""Only save a verified, disposable test file on the dedicated Harmony emulator."""
import time
import urllib.request
from simulator_thread_preview import device, menu, icon, wait_for, dump, act, bundle
from simulator_workspace import click_key

def run():
    assert bundle.endswith('qa')
    target='/storage/media/100/local/files/Docs/Download/T3-Pocket-Test.csv'
    assert 'T3-Pocket-Test.csv' not in device('shell','ls','/storage/media/100/local/files/Docs/Download')
    opener=urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(urllib.request.Request('http://127.0.0.1:45820/qa/reset-browser',data=b''),timeout=3) as response:
        assert response.status==200
    menu('浏览器预览')
    rows=wait_for('标签 2','可操作','https://fixture.invalid/new')
    icon('刷新页面','打开网页')
    wait_for('另存为','暂不保存','5 字节')
    click_key('viewer-save-download')
    wait_for('T3-Pocket-Test.csv','Download')
    click_key('Download')
    wait_for('将文件保存至 "Download"','T3-Pocket-Test.csv')
    click_key('dialog_confirm')
    wait_for('已保存 T3-Pocket-Test.csv')
    assert device('shell','cat',target).strip()=='QA123'
    device('shell','rm',target)
    print('Download: exact fixture bytes in the chosen directory, then removed',flush=True)
    click_key('viewer-exit')
    wait_for('检查结果')

if __name__=='__main__':
    run()
