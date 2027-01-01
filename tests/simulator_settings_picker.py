"""Inspect synthetic catalog and version rows. Never press Save."""
from simulator_settings_studio import protect, back, visit, root, tap_label, expect, details
from simulator_smoke import act,bundle,wait_for,dump

def main():
    assert bundle.endswith('qa')
    protect()
    back('')
    visit('code/models',['源代码管理与问题','写作模型'],['提交和 PR 文案','评审指南'])
    details('提交和 PR 文案')
    try:
        expect('QA mini',fragment=True)
    except AssertionError:
        print('Panel QA: picker states', [label for label in ['没有匹配的可用模型','当前连接无设置写入权限','搜索模型名称、实例或 ID','详情','收起','评审指南','QA mini','Fixture model · codex · gpt-5.4','当前连接没有模型偏好写入权限'] if any(label in (n.get('text') or n.get('hint') or '') for n in dump())],flush=True)
        raise
    expect('Fixture model',fragment=True)
    print('Panel QA: source picker lists multiple Studio models',flush=True)
    root('code/models')
    visit('threads/server',['会话','环境会话偏好'],['默认模型','备用模型'])
    details('默认模型')
    expect('Fixture model',fragment=True)
    expect('QA mini',fragment=True)
    print('Panel QA: session default chooser exposes both isolated models',flush=True)
    root('threads/server')

def instance_project():
    protect()
    back('')
    visit('providers/environments',['提供商','账号与环境'],['Fixture'])
    details('Fixture')
    expect('驱动 · codex')
    expect('模型 · ',fragment=True)
    expect('版本 · ',fragment=True)
    print('Panel QA: instance metadata and installation status checked',flush=True)
    root('providers/environments')
    visit('projects',['项目'],['搜索项目或目录','差旅助手'])
    details('差旅助手')
    expect('/fixture/0')
    expect('默认模型 · gpt-5.4')
    expect('出差行程卡片')
    print('Panel QA: project overview displayed model, root and thread',flush=True)
    root('projects')

if __name__=='__main__':
    import sys
    if '--metadata' in sys.argv:
        instance_project()
    else:
        main()
