"""Navigate to a repository destination on the synthetic Studio. Never create or clone."""
from simulator_smoke import wait_for,bundle,act,dump,device
from simulator_deeplinks import launch
from urllib.parse import quote

def main():
    assert bundle.endswith('qa')
    wait_for('修复周报导出','周会摘要')
    url='https://fixture.invalid/qa/nested.git'
    target='https://app.t3.codes/new/add-project/destination?environmentId=fixture-studio&remoteUrl='+quote(url,safe='')
    launch(target.replace('&','\\&'))
    items=wait_for('‹  更换仓库','克隆并添加项目','/work/sandbox/nested',url)
    assert any(item.get('text')=='克隆并添加项目' and item.get('enabled')=='true' for item in items)
    print('Project QA: remote destination has matched root and repository without clone',flush=True)
    act('‹  更换仓库')
    wait_for('选择目标目录',url)
    print('Project QA: return preserved repository URL',flush=True)
    act('‹  更换来源')
    wait_for('打开 Studio 文件夹')
    act('打开 Studio 文件夹')
    wait_for('主目录','上一级')
    print('Project QA: Studio folder browser opened, no folder added',flush=True)

if __name__=='__main__':
    main()
