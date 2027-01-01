"""Read-only new task selection. Never import, create, pair or send."""
from simulator_smoke import bundle, device, act, wait_for, dump
import time

import sys

def back():
    device('shell','uitest','uiInput','keyEvent','Back')
    time.sleep(.65)

def attachment():
    assert bundle.endswith('qa')
    wait_for('添加文件')
    if any(row.get('text')=='添加文件' for row in dump()):
        act('添加文件')
        # Look up only this QA document. Never choose an existing personal file.
        sample = 'PocketQA_ReviewNotes_0108.txt'
        time.sleep(1)
        names={r.get('text') for r in dump()}
        if {'仅可访问所选项目','安全访问文件管理','知道了'}<=names:
            act('知道了')
        rows=dump()
        if not any(r.get('text')==sample for r in rows):
            if any(r.get('text')=='浏览' for r in rows):
                act('浏览')
            if any(r.get('text')=='我的手机' for r in dump()):
                act('我的手机')
            act('Download')
        wait_for(sample)
        act(sample)
        for _ in range(6):
            names={n.get('text') for n in dump()}
            if '预览 · '+sample in names: break
            if '打开' in names:
                act('打开')
                break
            if '选择' in names:
                act('选择')
                break
            time.sleep(.4)
        act('预览 · '+sample)
        wait_for('QA unsubmitted attachment fixture. No network or submission.','返回草稿')
        act('返回草稿')
        wait_for('预览 · '+sample,'移除附件')
        act('移除附件')
        wait_for('添加文件')
        print('Draft QA: local attachment text opened, returned and removed before submit',flush=True)

def files_from_draft():
    assert bundle.endswith('qa')
    act('项目文件')
    wait_for('src','sample-0.txt')
    print('Draft QA: file tree opened from the conversation draft',flush=True)
    from simulator_workspace import click_key
    click_key('file:src')
    wait_for('fixture.txt')
    click_key('file:src/fixture.txt')
    wait_for('Nested fixture content','复制全文')
    # The left pane's identically labelled chevron cancels the draft. Back belongs to the inspector.
    back()
    wait_for('fixture.txt')
    assert not any(n.get('text')=='复制全文' and n.get('visible')!='false' for n in dump())
    back()
    wait_for('新建','添加项目','项目文件')
    print('Draft QA: file body returned to tree then unsubmitted draft',flush=True)

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    act('修复周报导出')
    wait_for('检查结果','Open guide')
    act('✎')
    wait_for('新建','添加项目','项目文件')
    print('Draft QA: new conversation project selector',flush=True)
    if '--files-only' in sys.argv:
        # Keep both returns in the same journey, independent of keyboard setup.
        attachment()
        files_from_draft()
        return
    if '--attachment-only' in sys.argv:
        attachment()
        return
    if '--remote-only' not in sys.argv:
        if '--project-only' not in sys.argv:
            for row in dump():
                label=row.get('text','')
                if label.startswith('会话设置 · '):
                    act(label)
                    wait_for('‹  会话设置 · 返回草稿','权限')
                    act('‹  会话设置 · 返回草稿')
                    print('Draft QA: settings and interaction mode, back to draft',flush=True)
                    break
            for row in dump():
                label=row.get('text','')
                if label.startswith('本地 · '):
                    act(label)
                    wait_for('‹  分支 · 返回草稿')
                    act('‹  分支 · 返回草稿')
                    print('Draft QA: branch list and back to draft',flush=True)
                    act('使用新工作树')
                    # Enabling a new worktree navigates directly to repository selection.
                    nodes=wait_for('‹  仓库 · 返回草稿','全选','清空','QA nested\nlibs/nested')
                    assert all('QA bare' not in n.get('text','') for n in nodes)
                    print('Draft QA: repository picker excludes repositories without commits',flush=True)
                    act('‹  仓库 · 返回草稿')
                    act('切回本地')
                    break
            if '--attachment-only' in sys.argv:
                attachment()
                return
            if any(n.get('text')=='添加文件' for n in dump()):
                attachment()
            files_from_draft()
        act('连接')
        wait_for('选择项目','＋ 新连接 · 扫码或粘贴配对链接','搜索项目名称或路径')
        print('Draft QA: project picker and connection chooser',flush=True)
        act('＋ 新连接 · 扫码或粘贴配对链接')
        wait_for('扫描配对码','或粘贴 HTTPS 配对链接','取消添加')
        print('Draft QA: pairing form and scanner entry present',flush=True)
        act('取消添加')
        wait_for('选择项目','添加项目')
        print('Draft QA: pairing canceled back to the connection list',flush=True)
    else:
        act('连接')
        wait_for('选择项目','添加项目')
    act('添加项目')
    wait_for('打开 Studio 文件夹','克隆远端仓库')
    print('Draft QA: add project source list',flush=True)
    act('克隆远端仓库')
    rows=wait_for('选择目标目录')
    assert any(r.get('text')=='选择目标目录' and r.get('enabled')=='false' for r in rows)
    print('Draft QA: empty repository cannot advance to destination',flush=True)
    assert bundle.endswith('qa')
    from simulator_review import fill
    fill('仓库 URL 或 GitHub 的所有者/仓库名','qa/nested')
    wait_for('qa/nested','选择目标目录','‹  更换来源')
    act('选择目标目录')
    rows=wait_for('‹  更换仓库','克隆并添加项目','/work/sandbox/nested')
    assert any(n.get('text')=='https://fixture.invalid/qa/nested.git' for n in rows)
    print('Draft QA: destination joined to the synthetic root, clone not submitted',flush=True)
    act('‹  更换仓库')
    act('‹  更换来源')
    wait_for('打开 Studio 文件夹')
    if any(n.get('text')=='新建 Git 项目' for n in dump()):
        act('新建 Git 项目')
        rows=wait_for('创建 Git 项目')
        assert any(r.get('text')=='创建 Git 项目' and r.get('enabled')=='false' for r in rows)
        print('Draft QA: blank project name disables creation',flush=True)
        act('‹  更换来源')
    act('打开 Studio 文件夹')
    wait_for('‹  更换来源','主目录','上一级')
    print('Draft QA: local folder browser, no folder chosen',flush=True)
    act('‹  更换来源')
    back()
    wait_for('修复周报导出')
if __name__=='__main__':
    main()
