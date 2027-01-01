"""Exercise launch Want delivery against the paired isolated fixture. No real links."""
from simulator_smoke import bundle, device, wait_for, dump, act
import time

def launch(url):
    device('shell','aa','start','-a','EntryAbility','-b',bundle,'-U',url)
    time.sleep(.8)

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    launch('t3-thread://v2/fixture-studio/qa-report')
    wait_for('Open guide')
    print('Links QA: v2 fixture entered the requested thread',flush=True)
    launch('https://app.t3.codes/workflows/fixture-studio/sample-workflow')
    wait_for('Review fixture run','Approve the fixture result?','check fixture')
    print('Links QA: hosted workflow opened in the selected environment',flush=True)
    device('shell','uitest','uiInput','keyEvent','Back')
    wait_for('Open guide')
    launch('t3-thread://v2/another-environment/qa-report')
    wait_for('链接属于另一个环境。请在设置中切换到已配对的环境再打开链接。','Open guide')
    print('Links QA: cross-environment URI rejected without leaving the thread',flush=True)
    launch('t3-thread://v2/fixture-studio/nonexistent-qa-item')
    wait_for('找不到该会话，可能已归档或移除','Open guide')
    print('Links QA: unknown thread retained the workspace with a recovery message',flush=True)

    launch('t3-thread://v2/fixture-studio/')
    wait_for('找不到页面','返回首页')
    from simulator_workspace import click_key
    click_key('missing-home')
    wait_for('修复周报导出','周会摘要')
    print('Links QA: malformed URI recovered to the thread list',flush=True)

    from simulator_settings_studio import page,expect,root
    for name,path,label in [('new-threads','threads/server','默认模型'),('agent-behavior','threads/server','新会话的执行权限'),
                            ('project-grouping','general','按仓库分组')]:
        launch('https://app.t3.codes/settings/'+name)
        page(path)
        expect(label)
        print('Links QA: '+name+' registered settings alias',flush=True)
        root(path)
        device('shell','uitest','uiInput','keyEvent','Back')
        wait_for('修复周报导出')

    launch('https://app.t3.codes/settings/environment-new')
    wait_for('更新 Studio 连接','保留现有连接','扫描配对码')
    act('保留现有连接')
    page('environments')
    print('Links QA: add environment canceled, previous environment retained',flush=True)

if __name__=='__main__':
    main()
