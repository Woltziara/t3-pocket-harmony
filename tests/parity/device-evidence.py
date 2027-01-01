"""Index observed QA simulator checkpoints, never execute UI code.

python3 -B tests/parity/device-evidence.py
python3 -B tests/parity/device-evidence.py --check
python3 -B tests/parity/device-evidence.py --extra .local/this-run.log

Default inputs: .local/stage-*.log and .local/recheck25*.log. For a new run retain "CASE simulator_x",
the script's printed checkpoint(s), and "simulator_x exit N". --extra adds
explicit logs from the same isolated simulator run. Paths in the output are
relative to .local. Tracebacks, UI contents, host paths and credentials stay
out of the index. Script line anchors refer to current source, not a claim
that historical logs were produced by an identical binary or script.
"""
import argparse
import csv
from collections import Counter, defaultdict
from pathlib import Path
import re

here = Path(__file__).resolve().parent
root = here.parents[1]
local = root / '.local'
with (here / 'routes.tsv').open() as f:
    register = [r for r in csv.DictReader(f, delimiter='\t') if r['status'] != '排除']
routes = [r['route'] for r in register]
assert len(routes) == len(set(routes)) == 131
markers = []
residual_by_action = {}
observed = defaultdict(list)
failed = defaultdict(list)
limits = {}
scripts = {f.stem: f.read_text().splitlines() for f in here.parent.glob('simulator_*.py')}


def row(name):
    assert name in routes, name
    return name


def checkpoint(case, prefix, anchor, entries):
    """Connect only the specific assertions before this print to the registered route."""
    name = 'simulator_' + case
    lines = scripts[name]
    places = [i for i, text in enumerate(lines, 1) if anchor in text]
    assert len(places) == 1, (name, anchor, places)
    for key, detail, residual in entries:
        markers.append((name, prefix, f'{name}.py:{places[0]}', row(key), detail))
        if residual:
            residual_by_action[(key,detail)] = residual
            limits[key] = residual


def studio(prefix, anchor, *entries):
    checkpoint('settings_studio', 'Settings QA: ' + prefix, anchor, entries)


studio('synthetic Studio identity and pairing actions visible.', 'def protect(',
       ('Settings', '会话列表进入设置，出现搜索、环境与通用入口', '搜索结果及手机双列'),
       ('SettingsEnvironments', '环境列表显示隔离 Studio 和协议版本', '新增、移除或切换'),
       ('SettingsEnvironmentDetail', '显示环境协议、更新连接和解除配对入口', '实际更新与解除'))
studio('environment probe', "tap_label('连接诊断')",
       ('SettingsEnvironmentDiagnosis', '重新检查连接，身份和会话读取状态可见', '故障、复制诊断'),
       ('SettingsLinkedEnvironments', '关联列表打开 QA peer 查看只读权限', '实际关联与解绑'))
studio('access/permissions ', "visit('access/permissions'",
       ('SettingsAccess','从共享入口进入权限页','写权限委派'),
       ('SettingsAccessPermissions','查看授权、已授权与未授权项','断线和拒权重试'))
studio('code/hosts ', "visit('code/hosts'",
       ('SettingsAccessClient','授权客户端页可见当前设备与待处理设备','撤销、过期及失败'),
       ('SettingsEnvironmentSourceControl','从源控与问题进入托管服务列表','写权限与项目筛选'),
       ('SettingsSourceControlHost','确认 Git 与托管实例可见','站点写入'))
studio('providers/models ', "visit('providers/models'",
       ('SettingsSourceControlProvider','打开实例核对站点和账号','凭据保存和项目扫描'),
       ('SettingsIssueTrackerOverview','打开问题跟踪器列表并选择实例','跨环境筛选'),
       ('SettingsIssueTracker','打开跟踪器确认看板并返回','连接编辑'),
       ('SettingsProviderAccounts','从提供商进入模型目录','新增和刷新授权'),
       ('SettingsProviderModels','目录显示提供商和指定模型','收藏、隐藏和提交'))
studio('worktrees ', "('worktrees',[",
       ('SettingsTextGenerator','打开文本生成器及其模型列表','服务保存或移除'),
       ('SettingsTextGeneratorModels','确认生成器模型可见','搜索、复制和故障重试'),
       ('SettingsProviderEnvironments','选择账号与环境，展开指定实例','添加、切换和写入'),
       ('SettingsProviderSessions','打开项目历史会话并加载第二页','导入、删除和空列表'),
       ('SettingsWorktrees','打开工作树页核对夹具路径','路径变更和清理策略'))
studio('tools/servers ', "('tools/servers',[",
       ('SettingsTools','从工具进入服务器详情','添加服务器'),
       ('SettingsToolsServer','显示隔离服务器条目','认证、启停和删除'))
studio('labs ', "('labs',[", ('SettingsLabs','实验室显示分组及后台压缩','检索隐藏项或修改开关'))
studio('maintenance ', "('maintenance',[", ('SettingsEnvironmentMaintenance','维护显示运行时保活项','保存及策略限制'))
studio('voice/advanced/models ', "('voice/advanced/models',[",
       ('SettingsVoice','从语音进入高级','录音及系统授权'),
       ('SettingsVoiceAdvanced','从高级进入转录模型','设备排序和移除'),
       ('SettingsVoiceModels','转录模型页面显示夹具模型','下载、删除和重试'))
studio('about/diagnostics/trace ', "('about/diagnostics/trace',[",
       ('SettingsAbout','关于页进入诊断','更新、评分及版本'),
       ('SettingsDiagnostics','进入追踪统计，核对记录数及解析错误','报告复制与崩溃信息'))
studio('general ', "visit('general'", ('SettingsOrganization','通用页显示三种分组和语言入口','写偏好、语言切换和旧链'))
studio('navigation ', "visit('navigation'", ('SettingsNavigation','显示问题、PR、用量与重置入口','重置、排序和持久化'))

checkpoint('settings_access', 'Settings QA: PR routing', "page('environments/routing')", [
    ('SettingsPullRequestRouting','默认关闭，显示权限选项且无立即验证按钮','远端请求、改路由与跨环境行为')])
for path,key,step in [
    ('environments/linked/add','SettingsLinkEnvironment','添加关联环境页'),
    ('access/pair','SettingsPairingLink','新建配对链接页')]:
    checkpoint('settings_access','Settings QA: access denied, no write control available · '+path,
               "denied('"+path+"')",[(key,step+'在缺权时显示权限提示和重查入口，危险按钮不可用','已授权的生成、关联及撤销')])

for key, anchor, detail, residual in [
    ('SettingsScheduledTasks',"wait_for('新建任务','Fixture daily report')",'打开夹具任务列表，编辑和新增后均回列表','多环境筛选与断线'),
    ('SettingsScheduledTaskEdit',"act('Fixture daily report')",'已存任务查看目标、模型和时间，修改后确认放弃','保存及写失败'),
    ('SettingsScheduledTaskModel',"act('模型 ·",'打开模型选择器核对模型并返回编辑器','切换模型和保存'),
    ('SettingsScheduledTaskBranch',"act('feature/calendar')",'选择基准分支并确认回填草稿','分支搜索和失效项目'),
    ('SettingsScheduledTaskThread',"act('目标 · 新会话')",'进入目标选择器并取消返回','搜索、选择和清除已有会话'),
    ('SettingsScheduledTaskNew',"act('新建任务')",'新草稿展示目标和两种时间方式，退出回列表','创建和失败处理')]:
    checkpoint('settings','Settings QA: loopback task list',anchor,[(key,detail,residual)])

for key,anchor,detail,residual in [
    ('Home',"wait_for('跨项目联调'",'从分组和会话列表进入指定会话，切换共享标签后返回','搜索返回、宽窄布局与历史排序'),
    ('Thread',"click_key('thread-embedded-image')",'会话内预览图片、打开 Markdown 链接后回消息','真实发送与完整长会话'),
    ('ThreadFiles',"click_key('project-files')",'展开和折叠目录，打开子文件并返回文件列表','目录分页与权限变化'),
    ('ThreadFile',"click_key('file:src/fixture.txt')",'换行、复制入口、Markdown 源码切换、越界链接拦截、图片、视频末尾和嵌套链接返回','剪贴板内容、真实大文件及原生 PDF'),
    ('SettingsUsage',"click_key('nav-用量')",'用量池进入来源和账号，切年度报告、Token、费用和时间窗口','实时提供商数据与失效窗口'),
    ('SettingsUsageSource',"act('Fixture source",'进入夹具用量来源并返回','编辑、移除、失败和锁定'),
    ('SettingsUsageAccount',"act('codex · 查看限额')",'进入账号确认剩余额度并返回','真实重置时间及账号策略'),
    ('Wrapped',"act('年度报告')",'打开年度报告确认提问与会话数后返回','分享导出和原版逐页动画')]:
    checkpoint('workspace','QA passed for nested files',anchor,[(key,detail,residual)])
checkpoint('workspace','QA subscription:',"act('codex · 查看限额')",[
    ('SettingsUsageAccount','订阅独立推送配额账号，在详情内来回切换 62% 剩余与 38% 已用并返回','外部来源真实限流和断连后刷新')])


for prefix, key, detail, residual in [
    ('Browser:', 'ThreadBrowserPreview', '过滤两标签，最近页、画面、刷新、后退、切页及交回再接管','真实流、断线后控制归属与末标签退出'),
    ('Local: isolated', 'ThreadLocalPreview','隧道加载脚本、页面跳转、后退和刷新','真机 HTTPS 证书与服务'),
    ('Local: filtered', 'ThreadLocalPreview','历史回环正文加载与刷新','真机 HTTPS 证书与服务'),
    ('Files:', 'ThreadFile', 'HTML 源码切换、EPUB 翻章与损坏重试、行锚点和返回位置、音频就绪','音频听感、原生 PDF 和真实大文件'),
    ('Attachments:', 'ThreadAttachment','消息多图往返、语音播放态和 EPUB 翻章','实际听感、保存和 PDF')]:
    checkpoint('thread_preview',prefix,'print(\''+prefix.split(' ')[0],[(key,detail,residual)])

for prefix, entries in [
    ('Terminal:', [('ThreadTerminal','两终端切换，只读态无发送、新建和关闭控件，返回原会话','真实终端写入及断线')]),
    ('Background jobs', [
        ('ThreadBackgroundWork','打开后台任务，核对待处理状态并返回','停止与并发更新'),
        ('ThreadAgents','从子代理入口选择远端父会话并返回列表','多层树和不可达子会话'),
        ('LinkedThread','关联远端只读内容可见，返回子代理列表','直连、重新配对与断网恢复'),
        ('LinkedThreadFullscreen','关联会话全屏后核对正文，再还原','转屏和系统手势')]),
    ('Handoff target', [
        ('ThreadHandoff','选择目标机确认后取消，回原会话','实际交接、选项目及失败保留'),
        ('ThreadGuestShare','创建访客链接到确认页后取消，回原会话','生成、传播与撤销链接')]),
    ('Workspace folder', [
        ('ThreadWorkspace','移动工作区页面进入文件夹选择后取消，回原会话','实际更换项目、无项目及失败保留'),
        ('ThreadWorkspaceFolder','目录页显示使用当前目录，返回工作区','迁移和权限失败')]),
    ('Group selected',[('Thread','加入指定会话组，重开组菜单，切回原组并检查会话内容','列表组编辑、持久化与真实写入')])]:
    checkpoint('thread_actions',prefix,"print('"+prefix,entries)

checkpoint('entrypoints','Verified WorkflowRun', "report('WorkflowRun",[
    ('WorkflowRun','会话列表打开夹具运行，核对问题与步骤，逐层系统返回','答复、取消、跨环境及历史运行'),
    ('WorkflowStep','打开只读步骤查看结果，系统返回运行详情','步骤写入与缺失状态')])

for key, detail, residual in [
    ('PullRequestFilterSearch','按作者筛选并核对结果与清空入口','多字段组合和无结果'),
    ('PullRequest','清空筛选后打开 PR，核对文件数与编辑入口','合并、关闭和权限变化'),
    ('PullRequestFiles','加载第二页并确认后续文件可见','超长列表和分页错误'),
    ('PullRequestFile','差异里下一文件与上一文件往返','二进制、超大差异'),
    ('PullRequestInlineComment','选新增行，保存行内草稿，返回显示草稿数','跨端冲突及真实发布'),
    ('PullRequestReview','核对草稿位置并提交到夹具，返回草稿数归零','外部评审、失败保留'),
    ('PullRequestDiscussion','讨论翻页、回复回显及解决状态','真实发布、撤销解决和冲突'),
    ('PullRequestGuideStop','导读到文件并返回，再打开下一章','最终章节和过期链接'),
    ('PullRequestReviewers','选择审阅者并核对详情回显','取消、撤销和真实提交'),
    ('PullRequestLabels','选择 PR 标签并核对详情回显','移除、搜索和真实提交'),
    ('PullRequestEdit','修改描述并核对回显','标题、失败重试和真实写入'),
    ('IssueFilterSearch','按负责人筛选并核对结果','组合筛选及空结果'),
    ('Issue','打开问题并加载较早评论','关闭与重新打开'),
    ('IssueAssignees','选择负责人并核对回显','解绑和实际提交'),
    ('IssueLabels','选择问题标签并核对回显','移除和实际提交'),
    ('IssueEdit','编辑标题并核对回显','正文、冲突和真实写入'),
    ('GitOverview','从项目菜单打开 Git，核对刷新、分支和提交入口','真实仓库变化'),
    ('ThreadReview','读取轮次和工作区更改，折叠差异并查看文件','多轮次与拒权'),
    ('ThreadReviewComment','从差异行添加评审引用，确认回填会话','实际发送和草稿恢复'),
    ('ThreadPullRequests','打开关联 PR 进入详情并返回','条件分支是否新建关联及真实绑定'),
    ('GitConfirm','取消勾选一项，查看提交操作确认页','取消和写权限变更'),
    ('GitCommit','向夹具确认提交，重进后仅剩未选文件','真实提交和部分失败'),
    ('GitBranches','选择夹具分支，核对切换结果','真实检出、受保护分支和冲突')]:
    checkpoint('review','QA review: '+key,"note('"+key+"')",[(key,detail,residual)])

for prefix, anchor, entries in [
    ('Simulator QA: synthetic pairing',"act('确认连接')",[
        ('Welcome','从首次扫码和粘贴页用合成链接进入列表','扫码、已登录及目录恢复'),
        ('ConnectionsNew','粘贴合成 HTTPS 链接，确认后返回会话列表','相机实扫、手填两栏和真实授权')]),
    ('Simulator QA: answering a workflow', "act('Approve')",[
        ('WorkflowRun','回答夹具问题，确认状态、结果和问题刷新','真实工作流和历史补查'),
        ('WorkflowStep','进入工作流步骤，确认正文并返回','步骤错误和失效')]),
    ('Simulator QA: native Markdown',"wait_for('已复制代码')",[
        ('Thread','会话标题、清单、代码复制反馈','实际发送和长会话')]),
    ('Simulator QA: the selected thread', "wait_for('周会摘要', draft)",[
        ('Home','切换第二会话后杀进程，启动保留选中项','搜索和历史排序'),
        ('Thread','未发送草稿在重启后恢复','实际发送与多环境')])]:
    checkpoint('smoke',prefix,anchor,entries)

# These checkpoints are emitted by a shared helper immediately after each visit.
# A missing optional row or an aborted loop leaves its route without a positive.
for path,key,detail,residual in [
    ('appearance','SettingsAppearance','外观页核对跟随系统、浅色和深色','切换与重启后生效'),
    ('rows','SettingsThreadRows','检查会话行预览及最小行高两端文案','滑动调高、字段与手势编辑'),
    ('keyboard','SettingsKeyboard','键盘页显示回车换行和发送选项','切换、保存和实际输入'),
    ('chat','SettingsFollowUp','聊天页显示排队和引导的发送解释','修改偏好、实际发送与附件缩放'),
    ('diffs','SettingsDiffs','差异页核对默认收起和展开选项','切换、忽略空白及实际差异'),
    ('general/language','SettingsLanguage','打开语言页，确认系统默认与 English','切换、翻译和持久化'),
    ('threads','SettingsThreads','会话页可见默认模型','修改模型、权限与组织策略'),
    ('notifications','SettingsNotifications','通知页有本机工作提醒入口','云注册、系统授权、拒绝及返回'),
    ('about/storage','SettingsClientStorage','存储页面可见清空离线会话缓存入口','实际清理、取消及连接保留'),
    ('about/legal','SettingsLegal','进入法律信息页，确认产品标题','外链、重试和关闭'),
    ('about/licenses/t3','SettingsOpenSourceLicenses','打开开源许可列表，定位指定产品','搜索和空清单'),
    ('about/licenses/t3','SettingsOpenSourceLicense','选择指定许可后显示 MIT 标题','正文、来源和不存在的许可'),
    ('archive','SettingsArchive','归档页显示查看归档会话操作','进入结果、筛选、恢复和排序')]:
    checkpoint('settings_more','Settings QA: '+path+' · ', "('"+path+"',[", [(key,detail,residual)])

checkpoint('settings_studios','Settings QA: synthetic Studio metadata read', "tap_label('读取名称、图标与版本')", [
    ('SettingsEnvironmentDetail','打开当前环境详情，读取合成名称和连接地址，核对置顶和重连入口','实际更新、置顶、切换、删除和重连')])
checkpoint('settings_studios','Settings QA: current HTTPS route', "page('environments/detail/route')", [
    ('SettingsEnvironmentRoute','进入当前 HTTPS 地址，核对验证、改址和重新配对入口，断言移除操作不可见','添加、验证、编辑与移除其他地址')])

for prefix, key, detail, residual in [
    ('new conversation project selector','NewTaskProject','从新建会话入口确认新建与添加项目操作','实际搜索、选择项目和草稿恢复'),
    ('settings and interaction mode','NewTaskThreadSettings','打开会话设置核对默认模式，点返回草稿','模式切换、持久化与真实发送'),
    ('branch list','NewTaskBranch','从本地分支入口确认分支页标题并点返回草稿','实际列表内容、检出、搜索及权限失败'),
    ('project picker','NewTaskProject','从连接进入项目选择，确认项目搜索框和新连接入口','实际搜索、选中及草稿恢复'),
    ('project picker','NewTaskEnvironment','项目选择页出现新增连接入口','切换、置顶及返回后环境身份'),
    ('pairing form','ConnectionsNew','从添加连接进入配对页，核对扫码、粘贴及取消入口','真实扫码、地址提交和失败留页'),
    ('pairing canceled','Connections','从连接列表打开新配对，取消后回到列表并核对添加项目入口','切换连接及成功配对后返回'),
    ('add project source','AddProject','从项目选择进入添加项目，确认目录与克隆入口','来源能力变化与添加后返回'),
    ('empty repository','AddProjectRepository','进入克隆表单，空输入时目标目录按钮禁用','地址填写、搜索和真实克隆'),
    ('blank project name','AddProjectNew','新建项目表单空名称时创建按钮禁用','合法提交、同名和写失败'),
    ('local folder browser','AddProjectLocal','点打开 Studio 文件夹后检查更换来源入口','目录内容、选中、返回后草稿与真实写入')]:
    checkpoint('draft','Draft QA: '+prefix,"print('Draft QA: "+prefix,[(key,detail,residual)])


checkpoint('inspector','Inspector QA: local agent maximized', "click_key('inspector-fullscreen')", [
    ('ThreadAgents','同环境代理列表打开检查器，退出最大化后逐层返回列表和来源','多层树、切换目标和不可达节点'),
    ('ThreadInspectorFullscreen','检查器最大化保持详情，系统返回还原后原详情仍在','转屏、跨环境和断线')])

for mode,detail in [
    ('triple','全展开'),
    ('left-expanded-right-half-folded','左展开右半折，附加检查左右控件分区'),
    ('left-half-folded-right-expanded','左半折右展开'),
    ('double','双屏'),
    ('single','单屏')]:
    checkpoint('fold',mode+' draft and thread retained, editor bounds','print(mode,', [
        ('Thread',detail+'核对草稿、会话、导航与输入区边界','发送、长列表与实体折叠屏')])
checkpoint('fold','Opened file, expansion state and draft survived folding',"print('Opened file",[
    ('ThreadFiles','切换折叠状态，返回文件列表仍能定位已展开文件','分页与实际编辑'),
    ('ThreadFile','展开嵌套文件后双屏、单屏、全展开保留正文，返回后仍有草稿','剪贴板内容、原生 PDF、真实大文件和音频听感')])

for prefix, key, detail, residual in [
    ('v2 fixture','Thread','用 v2 自定义链接启动，核对目标会话内容','外部浏览器启动、旧版本和真实会话'),
    ('hosted workflow','WorkflowRun','以带环境 ID 的 HTTPS 链接进入工作流，核对问题和步骤入口','真实外链分发、取消与历史运行'),
    ('cross-environment','Thread','系统返回原会话后访问其他环境链接，环境提示与原消息同时可见','切换环境并再次打开'),
    ('unknown thread','Thread','同环境缺失会话出现恢复提示，仍显示原会话','已归档、离线与真实移除')]:
    checkpoint('deeplinks','Links QA: '+prefix,"print('Links QA: "+prefix,[(key,detail,residual)])

checkpoint('deeplinks','Links QA: add environment canceled', "act('保留现有连接')",[
    ('SettingsEnvironmentNew','添加环境链接打开直连表单，取消后保留连接并退回环境面板','配对和环境切换')])
checkpoint('settings_picker','Panel QA: source picker', "print('Panel QA: source picker lists multiple Studio models'",[
    ('SettingsModelPicker','源控文案选择器列出 QA 候选模型和筛选入口，不更改默认项','无可用模型、跨环境与写入失败')])
checkpoint('settings_picker','Panel QA: instance', "expect('驱动 · codex')",[
    ('SettingsProvider','点进独立实例核对驱动、版本和已安装状态','环境矩阵、真实授权变更、删除')])
checkpoint('smoke_light','Composer QA: model sheet opened',"click_key('composer-model')",[
    ('ThreadSettingsSheet','当前会话顶部入口打开模型选择器并显示搜索框','选模型、模型参数、收藏与重启恢复')])
checkpoint('settings_picker','Panel QA: project overview', "expect('出差行程卡片')",[
    ('SettingsProjectOverview','查看项目根路径、默认模型及会话标题','检索空目录、归档项目与分页')])
checkpoint('settings_picker','Panel QA: session default chooser', "print('Panel QA: session default chooser exposes both isolated models'",[
    ('SettingsModel','会话偏好中展开默认模型详情并核对两个候选项，未修改','跨设备选择、写后回读和无合格供应商')])
checkpoint('destination','Project QA: remote destination', "items=wait_for('‹  更换仓库'",[
    ('AddProjectDestination','带环境 ID 进入仓库目标目录，核对合成默认路径与仓库 URL','系统键盘手输、克隆执行和权限变化')])
checkpoint('destination','Project QA: return preserved', "wait_for('选择目标目录',url)",[
    ('AddProjectRepository','目标目录返回仓库页，保留夹具 URL','手输 GitHub 简写、断线和真实仓库发现')])
checkpoint('destination','Project QA: Studio folder browser', "act('打开 Studio 文件夹')",[
    ('AddProjectLocal','进入本地目录选择页，主目录和上一级可见','系统写操作、添加并返回草稿')])
checkpoint('welcome','Welcome QA: fresh bundle', "rows=wait_for('欢迎使用 T3 Pocket','扫描配对码','或粘贴 HTTPS 配对链接','分别输入地址和配对码')", [
    ('Welcome','新安装的隔离包出现扫码和粘贴入口，无登录要求','实际扫码和相机权限拒绝')])
for token,route in [('project-grouping','SettingsProjectGrouping'),('new-threads','SettingsEnvironmentNewThreads'),
                    ('agent-behavior','SettingsEnvironmentAgentBehavior')]:
    checkpoint('deeplinks','Links QA: '+token+' registered settings alias',"print('Links QA: '+name",[
        (route,'系统 URI 别名打开设置页，检查具体控件和返回','外部浏览器跳转及偏好保存')])
checkpoint('group','Groups QA: editor opened', "click_key('edit-thread-group-group-example')", [
    ('ThreadGroupEdit','进入分组编辑，核对原名与解散入口，未保存返回','确认解散、名称边界及跨端更新')])

checkpoint('device_stream','PASS: two host routes', "print('PASS: two host routes", [
    ('ThreadDevicePreview','双主机解码、换向、触摸映射、返回和释放','真实 Studio 设备流')])
checkpoint('preview_download','Download: exact fixture bytes', "print('Download: exact", [
    ('ThreadBrowserPreview','系统保存并核对五字节内容','真实站点大文件')])
checkpoint('document','MCP QA: synthetic resource read', "print('MCP QA: synthetic", [
    ('ThreadMcpApp','合成资源读取、工具执行、上下文更新与拒绝后续调用','真实授权工具')])
checkpoint('document','MCP QA: isolated viewer launched', "click_key('app-tool-view')", [
    ('ThreadMcpApp','从工具记录进入全屏，确认资源读取前有授权入口','真实授权工具')])
checkpoint('document','MCP QA: reload and exit', "print('MCP QA: reload and exit", [
    ('ThreadMcpApp','重新加载并退出全屏，恢复原时间线','设备签名资源交互')])
checkpoint('queue','Queue QA: held row opened', "click_key('queue-edit-qa-run')", [
    ('ThreadQueue','进入队列编辑器，核对原始消息内容','保存、移动、取消和真实队列状态')])
checkpoint('queue','Queue QA: queued model menu', "click_key('queue-model-qa-run')", [
    ('ThreadSettingsSheet','在排队条目上打开独立模型菜单，确认可恢复原模型','排队模型切换和持久化')])
checkpoint('queue','Queue QA: discard returned', "click_key('composer-model')", [
    ('ThreadSettingsSheet','放弃修改后回到队列，输入区模型选择器可打开','语言选项和选定模型保存')])
checkpoint('draft','Draft QA: repository picker excludes', "nodes=wait_for('‹  仓库", [
    ('NewTaskRepositories','进入仓库页，列出有提交的仓库并过滤无提交仓库','超过八个仓库和新工作树执行')])
checkpoint('draft','Draft QA: local attachment text', "act('预览 · '+sample)", [
    ('NewTaskAttachment','从隔离文件选择器打开文本，读到正文后返回并移除草稿附件','系统拒权、大文件及选择中切换环境')])
checkpoint('draft','Draft QA: file tree opened', "act('项目文件')", [
    ('NewTaskFiles','草稿项目入口展示根目录和文件','空项目与目录失败恢复')])
checkpoint('draft','Draft QA: file body returned', "click_key('file:src/fixture.txt')", [
    ('NewTaskFile','进入嵌套文件，正文与复制入口出现，退出回到目录和草稿','大文件和返回后的文字选区')])
checkpoint('draft','Draft QA: destination joined', "act('选择目标目录')", [
    ('AddProjectDestination','隔离仓库地址解析到默认路径，打开克隆目的地后返回','克隆、冲突处理与取消在途下载')])
checkpoint('attachments','Document QA: gallery opened', 'attachments()',[
    ('ThreadAttachment','展开隔离消息的双图片库并来回翻页','保存到相册与系统预览器')])
checkpoint('attachments','Document QA: voice playback', 'attachments()',[
    ('ThreadAttachment','进入音频控件，播放后控件显示暂停','实际听感、系统音频中断及保存')])
# Explicit adjacent actions. A related dialog or label cannot substitute for its own route.
checkpoint('deeplinks','Links QA: malformed URI', "click_key('missing-home')", [
    ('NotFound','已注册路径参数缺失时展示找不到页面，返回首页出现会话列表','平台未交付给应用的链接')])

limits.update({

    'AddProjectDestination':'空地址时禁用下一步不证明已进入目标目录选择',
    'ConnectOnboarding':'云配置与登录前提未满足，直连不覆盖此流程',


})
for key in limits:
    row(key)


def failure(case, text):
    """Only a recognisable attempted assertion maps to a route. Menu setup is not a visit."""
    def result(key, description):
        return row(key), description

    if case == 'simulator_entrypoints' and "wait_for('修复周报导出')" in text and 'workflow-step-' not in text:
        return result('Home','工作流入口前的会话列表定位失败，未判定工作流页失败')
    if case == 'simulator_settings':
        if 'feature/calendar' in text:
            return result('SettingsScheduledTaskBranch','未等到分支列表')
        if '重置导航标签' in text:
            return result('SettingsNavigation','未等到重置和标签控件')
        if '返回任务列表' in text and '模型 · ' in text:
            return result('SettingsScheduledTaskEdit','编辑已有任务时字段断言未通过')
    if case == 'simulator_settings_studio':
        if 'QA peer' in text:
            return result('SettingsLinkedEnvironments','关联环境详情控件不可见')
        if '重置导航标签' in text:
            return result('SettingsNavigation','未找到重置标签入口')
    if case=='simulator_thread_preview' and 'https://fixture.invalid/new' in text and '标签 2' in text:
        return result('ThreadBrowserPreview','上轮已修改浏览器历史，复位隔离服务后重新核对初始 URL 和交互')
    if case=='simulator_review' and 'input did not settle' in text and '指定会话轮次' in text:
        return result('ThreadReview','轮次输入确认超时，从同一会话的 Git 入口复验')
    if case=='simulator_review' and 'Missing on the simulator screen: 问题,' in text:
        return result('IssueFilterSearch','从全局 PR 退出后控件仍在旧分栏，改用夹具会话深链接定位项目')
    if case=='simulator_review' and 'Missing on the simulator screen: 问题' in text:
        return result('IssueFilterSearch','从 PR 返回后未定位项目问题页签，复验时从该项目文件入口进入')
    if case == 'simulator_thread_preview':
        if '检查结果' in text and '会话操作' in text:
            return result('Thread','会话操作入口定位失败，未判定预览页失败')
        if 'QA first chapter' in text or 'EPUB stage:' in text:
            return result('ThreadFile','进入 EPUB 后未等到首章完整断言')
        if '刷新页面' in text or '↻' in text:
            return result('ThreadBrowserPreview','刷新入口或可用性断言失败')
    if case=='simulator_draft':
        if 'qa/nested' in text and 'Missing on the simulator screen:' in text:
            return result('AddProjectDestination','自动输入后未读到完整地址；附件和文件按独立用例重跑，目标目录有单独验证')
        if 'qa/ne' in text and 'input did not settle' in text:
            return result('AddProjectDestination','仓库地址有未提交的预编辑文字，退出键盘后核对完整地址与目标')
        if any(tag in text for tag in ['仓库 URL 或 GitHub','fixture.invalid/qa/','选择目标目录','qa/nested']):
            return result('AddProjectDestination','未完成模拟键盘输入，未核对克隆目标')
        if '预览 · ' in text or 'attachment()' in text or 'QA unsubmitted attachment' in text:
            return result('NewTaskAttachment','首次读取本地正文时崩溃，回调修复后已重跑')
        if 'fixture.txt, 搜索文件' in text or '新建, 添加项目' in text or 'fixture.txt, 搜索文档' in text:
            return result('NewTaskFile','页面返回步骤定位失败，项目文件与草稿的返回按钮重名')
    if case in ('simulator_attachments','simulator_thread_attachments') and '检查结果' in text:
        return result('ThreadAttachment','附件入口滚动后标题不在可见区域，脚本未通过')
    if case=='simulator_fold' and ('检查结果' in text or '目前进展如何' in text):
        return result('Thread','折叠前未定位到正文或原草稿，后续保留现有文字再跑')
    if case=='simulator_review' and 'src/one.ts' in text and '刷新 Git 状态' in text:
        return result('GitOverview','复用提交后的隔离数据，只剩第二个工作区文件，需重置模拟数据')
    if case=='simulator_review' and '展开差异' in text:
        return result('ThreadReview','差异面板未核对到展开入口')
    if case=='simulator_review' and 'Missing on the simulator screen: 检查结果' in text and 'GitOverview' not in text:
        return result('GitOverview','项目菜单前未定位到夹具会话，未进入 Git')
    if case=='simulator_document' and 'qa.tools' in text:
        return result('ThreadMcpApp','首次打开嵌入工具时未核实全屏应用')
    if case=='simulator_settings_picker' and 'QA mini' in text:
        return result('SettingsModelPicker','模型选择器未看到第二个候选模型')
    if case=='simulator_queue' and '队列' in text:
        return result('ThreadQueue','排队条目打开失败，检查是否恢复了之前的编辑状态')
    if case == 'simulator_draft' and '新建会话或添加项目' in text:
        return result('Home','会话列表未定位到新会话入口，尚未进入草稿')
    if case == 'simulator_settings_more':
        if '会话输入框 · 回车键' in text:
            return result('SettingsKeyboard','未找到会话输入框回车选项')
    if case == 'simulator_attachments':
        if 'preview-a.png' in text:
            return result('ThreadAttachment','首图入口或打开断言未通过')
        if 'Voice.wav' in text:
            return result('ThreadAttachment','语音播放控件未就绪')
        if 'QA first chapter' in text or 'QA second chapter' in text:
            return result('ThreadAttachment','附件电子书章节断言失败')
    if case == 'simulator_workspace' and 'codex · QA' in text:
        return result('SettingsUsageAccount','已收到独立 HTTP 账号，旧断言仍要求原生方案名；更新标签后复查')
    if case == 'simulator_workspace' and '切换到已用比例' in text:
        return result('SettingsUsageAccount','未找到账号已用比例切换入口')
    if case == 'simulator_review':
        if 'expected_title = fill(' in text and 'QA issue' in text:
            return result('IssueEdit','修改标题时输入断言未稳定')
        if 'workspace-tab-issues' in text:
            return result('IssueFilterSearch','工作区问题页签定位失败，未进入筛选')
        if '#73 · QA change' in text and '作者' in text:
            return result('PullRequestFilterSearch','PR 列表与作者筛选入口未就绪')
        if '保存行内草稿' in text:
            return result('PullRequestInlineComment','行内草稿保存控件不可见')
        if 'QA page two' in text:
            return result('PullRequestDiscussion','未等到讨论第二页')
        if "pick('审阅者'" in text:
            return result('PullRequestReviewers','审阅者选择或回显未确认')
        if 'fill(' in text and '回复讨论' in text:
            return result('PullRequestDiscussion','回复输入未稳定')
        if 'expected_body' in text:
            return result('PullRequestEdit','修改描述后内容未按预期回显')
    return None


def index_log(path):
    if not re.fullmatch(r'[\w.-]+\.log',path.name) or path.resolve().parent != local.resolve():
        raise ValueError('Expected one simulator log in .local/')
    lines=path.read_text(errors='replace').splitlines()
    headings=[]
    for i,content in enumerate(lines):
        match=re.fullmatch(r'CASE (simulator_\w+)',content)
        if match:
            headings.append((i,match.group(1)))
    if not headings:
        headings=[(0,'')]
    for n,(begin,case) in enumerate(headings):
        end=headings[n+1][0] if n+1<len(headings) else len(lines)
        block=lines[begin:end]
        status='无退出码'
        stop=end
        completed=False
        for i,line in enumerate(block):
            match=re.fullmatch(r'(simulator_\w+) exit (\d+)',line)
            if match and case in ('',match.group(1)):
                status='通过' if int(match.group(2))==0 else '中断'
                stop=begin+i+1
                completed=True
                break
        trace=next((i for i,line in enumerate(block) if line.startswith('Traceback (')),len(block))
        ref=f'{path.name}:{begin+1}-{stop}'
        panel_failure=False
        for i,line in enumerate(block):
            if (completed and begin+i+1>=stop) or i>=trace:
                break
            if case=='simulator_settings_more' and line.startswith('Panel QA failed '):
                path_key=line.split()[3] if len(line.split())>=4 else ''
                for expected,prefix,anchor,key,detail in markers:
                    if expected==case and prefix=='Settings QA: '+path_key+' · ':
                        failed[key].append(f'{path.name}:{begin+i+1} 设置页面控件或字段未找到')
                        panel_failure=True
                continue
            for expected,prefix,anchor,key,detail in markers:
                called_by_entry=case=='simulator_entrypoints' and expected=='simulator_thread_actions'
                attachment=case in ('simulator_attachments','simulator_thread_attachments') and prefix=='Attachments:'
                shared_guard=case in ('simulator_settings_more','simulator_settings_studios','simulator_settings_access') and expected=='simulator_settings_studio' and prefix.startswith('Settings QA: synthetic Studio identity')
                stream=case=='simulator_thread_preview' and expected=='simulator_device_stream'
                if case and expected!=case and not (stream or called_by_entry or attachment or shared_guard):
                    continue
                if line==prefix or line.startswith(prefix) and (
                    prefix.endswith((':',' ')) or not line[len(prefix):len(prefix)+1].isalnum()):
                    observed[key].append((f'{path.name}:{begin+i+1}（脚本{status}）',anchor,detail))
        if status=='中断' or trace<len(block):
            problem=failure(case,'\n'.join(block[trace:]))
            if problem:
                key, explanation=problem
                failed[key].append(f'{ref} {explanation}')
            elif not panel_failure:
                print('unassigned interruption:',ref,case)


def render():
    header=['route','simulator_checkpoint','actions_checked','current_test_anchor','stage_log_checkpoints',
            'stage_log_interruptions','not_verified']
    rows=[header]
    for key in routes:
        events=observed.get(key,[])
        outcome='有断言通过' if events else '断言未通过' if failed[key] else '未验'
        if events and failed[key]:
            outcome='有通过及失败记录'
        notes=[]
        anchors=[]
        refs=[]
        for source,anchor,detail in events:
            if detail not in notes:
                notes.append(detail)
                anchors.append(anchor)
            if source not in refs:
                refs.append(source)
        if events:
            remaining='；'.join(dict.fromkeys(residual_by_action[(key,detail)] for detail in notes))
        elif failed[key]:
            remaining='尚无该操作的成功标记，需复跑。'+limits.get(key,'')
        else:
            remaining='路由操作待验。'+limits.get(key,'阶段日志无独立完成标记')
        rows.append([key,outcome,'；'.join(notes) or '—','；'.join(anchors) or '—',
                     '；'.join(refs) or '—','；'.join(failed[key]) or '—',remaining])
    assert all(len(r)==len(header) and all(c and not any(v in c for v in '\t\r\n') for c in r) for r in rows)
    assert [r[0] for r in rows[1:]]==routes
    for key,state,action,anchor,success,failure_log,remaining in rows[1:]:
        assert (success!='—')==(anchor!='—')==(action!='—')==(key in observed), key
        assert (failure_log!='—')==(bool(failed.get(key))), key
    return rows


if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--check',action='store_true')
    cli.add_argument('--extra',nargs='*',type=Path,default=[])
    args=cli.parse_args()
    sources=set(local.glob('review26-*.log')) | set(local.glob('delta26mcp2.log')) | set(local.glob('stage-*.log')) | set(local.glob('recheck25*.log')) | {log.resolve() for log in args.extra}
    if not sources:
        cli.error('Missing .local/stage-*.log. Keep the existing index until evidence is available.')
    for log in sorted(sources):
        index_log(log)
    if not observed:
        cli.error('No completed simulator checkpoints. Retain the existing index and inspect the input format.')
    records=render()
    output=here/'device-evidence.tsv'
    data=''.join('\t'.join(fields)+'\n' for fields in records)
    if args.check:
        assert output.read_text()==data,'Rerun device-evidence.py to refresh the evidence index'
    else:
        output.write_text(data)
    print(len(records)-1,'routes;',len(sources),'logs;',Counter(x[1] for x in records[1:]))
