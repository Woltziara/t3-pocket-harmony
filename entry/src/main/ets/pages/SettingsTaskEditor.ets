import { languageLabel } from '../SettingsLocale'
import { util } from '@kit.ArkTS'
import { Session, Thread, Project, Model, StudioCatalog } from '../Wire'
import { studioRead, subscribe, taskWrite, sessionPermissions } from '../Studio'
import { ScheduledEntry, TaskDraft, TaskSnapshot, TaskGrants, scheduledLabel,
  localOnceTime, taskStatus, validateTask, taskChanges, taskPayload, taskDraftKey } from '../SettingsTasks'

const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const fill = $r('app.color.ui_fill')
const accent = $r('app.color.ui_accent')
const amber = $r('app.color.ui_attention')
const paper = $r('app.color.ui_on_accent')

interface GitRef { name: string; current: boolean; isDefault: boolean; isRemote?: boolean }
interface GitRefs { refs: GitRef[]; isRepo: boolean; nextCursor: number | null }
interface GitInput { cwd: string; limit: number; cursor?: number }
interface MutationResult { task: ScheduledEntry }
interface CatalogGrants { capabilities?: TaskGrants }
interface TaskRpcInput {}

@Component
export struct SettingsTaskEditor {
  @Prop @Watch('reload') session: Session
  @Prop @Watch('reload') online: boolean
  @Prop locale: string = 'zh'
  @Prop projects: Project[]
  @Prop threads: Thread[]
  @Link page: string
  onBack: (action?: () => void) => void = () => {}
  @State status: string = ''
  @State pageMode: string = 'list'
  @State query: string = ''
  @State timeZone: string = ''
  @State tasks: ScheduledEntry[] = []
  @State models: Model[] = []
  @State writable: boolean = false
  @State ready: boolean = false
  @State saving: boolean = false
  @State draft: TaskDraft = new TaskDraft()
  @State refs: GitRef[] = []
  @State refsStatus: string = ''
  @State refsLoading: boolean = false
  @State nextCursor: number | null = null
  @State errorText: string = ''
  @State dirty: boolean = false
  private grants: TaskGrants = {}
  private unsubscribe?: () => void
  private version: number = 0
  private refsVersion: number = 0
  private attempted: boolean = false
  private commandId: string = ''
  private originalKey: string = ''

  aboutToAppear(): void {
    this.onBack(() => { this.back() })
    this.reload()
  }

  aboutToDisappear(): void {
    this.onBack(undefined)
    this.version++
    this.refsVersion++
    this.unsubscribe?.()
  }

  back(): void {
    if (this.saving) return
    if (this.pageMode === 'list') { this.page = ''; return }
    if (this.pageMode !== 'edit') {
      this.refsVersion++
      this.setPage('edit')
    } else if (taskDraftKey(this.draft) !== this.originalKey) {
      this.getUIContext().showAlertDialog({
        title:'放弃修改？', message:'已填写的内容将丢失。',
        primaryButton:{value:languageLabel(this.locale,'keep-editing','继续编辑'),action:() => {}},
        secondaryButton:{value:languageLabel(this.locale,'discard','放弃'),action:() => { this.resetForm() }}
      })
    } else this.resetForm()
  }

  setPage(mode: string): void {
    this.query = ''
    this.pageMode = mode
  }

  resetForm(): void {
    this.draft = new TaskDraft()
    this.dirty = false
    this.errorText = ''
    this.attempted = false
    this.commandId = ''
    this.originalKey = ''
    this.setPage('list')
  }

  async reload(): Promise<void> {
    if (this.saving && this.online) return
    this.saving = false
    this.refsVersion++
    const version = ++this.version
    this.unsubscribe?.()
    this.unsubscribe = undefined
    this.writable = false
    this.ready = false
    this.tasks = []
    this.models = []
    this.grants = {}
    if (!this.online) { this.status = 'Studio 已断开，请重连后再试'; this.attempted = true; return }
    this.status = '正在读取定时任务…'
    try {
      const scopes = await sessionPermissions(this.session)
      if (version !== this.version) return
      if (!scopes.includes('orchestration:read')) { this.status = '当前配对没有会话读取权限'; return }
      const payload: TaskRpcInput = {}
      const catalog = await studioRead(this.session,'server.getConfig',payload) as StudioCatalog
      if (version !== this.version) return
      if (catalog.environment?.environmentId !== this.session.environmentId || !Array.isArray(catalog.providers)) {
        this.status = 'Studio 目录与当前连接不匹配'
        return
      }
      const capabilities = catalog.environment as CatalogGrants
      this.grants = capabilities.capabilities ?? {}
      const known: Model[] = []
      for (const p of catalog.providers) {
        if (!p.enabled || p.installed === false || p.auth?.status === 'unauthenticated' || p.availability === 'unavailable') continue
        for (const model of p.models ?? []) {
          if (model.slug && !model.isLegacy) known.push({instanceId:p.instanceId, model:model.slug})
        }
      }
      this.models = known
      this.writable = scopes.includes('orchestration:operate')
      this.unsubscribe = subscribe(this.session,'scheduledTasks.subscribe',payload,(value: Object) => {
        if (version !== this.version) return
        const result = value as TaskSnapshot
        if (!Array.isArray(result.tasks)) {
          this.ready = false
          this.status = '没有取得可识别的任务列表'
          return
        }
        this.tasks = result.tasks
        this.timeZone = result.timeZone || 'Studio 本地时间'
        this.status = this.writable ? '' : '当前配对仅可查看任务'
        this.ready = true
      }, () => {
        if (version !== this.version) return
        this.ready = false
        this.status = '定时任务订阅已断开，请检查 Studio 版本和权限'
      })
    } catch (e) {
      if (version === this.version) this.status = '未能读取当前环境，请检查连接与权限'
    }
  }

  begin(task?: ScheduledEntry): void {
    if (!this.ready || this.saving) return
    this.resetForm()
    this.draft = new TaskDraft(task)
    if (!task) {
      const project = this.projects.find((p: Project) => !p.archivedAt)
      if (project) this.selectProject(project)
      this.dirty = false
    }
    this.originalKey = taskDraftKey(this.draft)
    this.commandId = util.generateRandomUUID()
    this.setPage('edit')
  }

  selectProject(project: Project): void {
    if (this.draft.projectId !== project.id) {
      this.draft.projectId = project.id
      this.draft.threadId = ''
      this.draft.workspaceType = 'root'
      this.draft.baseRef = ''
      this.draft.model = project.defaultModelSelection ?? this.models[0]
      this.dirty = true
    }
    this.setPage('edit')
  }

  changed(): boolean {
    return taskDraftKey(this.draft) !== this.originalKey
  }

  editError(): string {
    if (!this.ready) return '等待任务列表同步'
    if (!this.writable) return '当前配对没有操作会话的权限'
    if (this.attempted) return '请返回列表，刷新并检查上次保存结果'
    return taskChanges(this.draft, this.tasks)
  }

  async listRefs(more: boolean): Promise<void> {
    const project = this.projects.find((row: Project) => row.id === this.draft.projectId && !row.archivedAt)
    if (!project?.workspaceRoot) { this.refsStatus = '所选项目没有可用目录'; return }
    const request = ++this.refsVersion
    const input: GitInput = { cwd:project.workspaceRoot, limit:100 }
    if (more && this.nextCursor !== null) input.cursor = this.nextCursor
    if (!more) this.refs = []
    this.nextCursor = null
    this.refsLoading = true
    this.refsStatus = ''
    try {
      const result = await studioRead(this.session,'vcs.listRefs',input) as GitRefs
      if (request !== this.refsVersion) return
      if (!result.isRepo || !Array.isArray(result.refs)) {
        this.refsStatus = '所选目录不是可用仓库'
        return
      }
      this.refs = this.refs.concat(result.refs)
      this.nextCursor = result.nextCursor ?? null
    } catch (e) {
      if (request === this.refsVersion) this.refsStatus = '无法读取分支，请检查项目后重试'
    } finally {
      if (request === this.refsVersion) this.refsLoading = false
    }
  }

  confirm(): void {
    if (this.saving || this.editError()) return
    this.errorText = validateTask(this.draft,this.projects,this.threads,this.models)
    if (this.errorText) return
    const version = this.version
    this.getUIContext().showAlertDialog({
      title: this.draft.original ? '保存任务修改？' : '创建定时任务？',
      message: this.draft.title.trim() + (this.draft.enabled ? ' 将在 Studio 中按计划自动运行。' : ' 将以暂停状态保存在 Studio。'),
      primaryButton: {value:languageLabel(this.locale,'cancel','取消'),action:() => {}},
      secondaryButton: {value:languageLabel(this.locale,'save','保存'),action:() => { if (version === this.version) this.commit() }}
    })
  }

  async commit(): Promise<void> {
    if (this.saving || this.editError() || this.pageMode !== 'edit') return
    this.errorText = validateTask(this.draft,this.projects,this.threads,this.models)
    if (this.errorText) return
    this.saving = true
    const version = this.version
    let sent = false
    try {
      const scopes = await sessionPermissions(this.session)
      if (version !== this.version || this.editError() || !this.online || !scopes.includes('orchestration:operate')) {
        this.errorText = '权限或任务已改变，请重新检查'
        return
      }
      const payload = taskPayload(this.draft,this.commandId,this.grants)
      sent = true
      const result = await taskWrite(this.session,'scheduledTasks.upsert',payload) as MutationResult
      if (version !== this.version) return
      if (!result.task?.id || (payload.id && result.task.id !== payload.id)) throw new Error('unexpected')
      this.resetForm()
      this.status = '已保存 · ' + result.task.title
    } catch (e) {
      if (version !== this.version) return
      this.attempted = sent
      this.errorText = sent ? '未确认保存结果，请刷新列表核对' : '暂时无法确认操作权限，请重试'
    } finally {
      if (version === this.version) this.saving = false
    }
  }

  @Builder
  choice(label: string, selected: boolean, action: () => void) {
    Row({space:8}) {
      Text(label).fontColor(ink).fontSize(15).layoutWeight(1)
      if (selected) { Text('✓').fontColor(accent).fontSize(15) }
    }.width('100%').constraintSize({minHeight:46}).padding(11).borderRadius(11).backgroundColor(fill)
      .accessibilityText(label + (selected ? '，已选中' : '')).onClick(action)
  }

  @Builder
  filterBox() {
    TextInput({text:this.query,placeholder:languageLabel(this.locale,'search-item','搜索')}).height(44).width('100%')
      .backgroundColor(fill).fontColor(ink).onChange((q: string) => { this.query = q })
  }

  matches(value: string): boolean {
    return value.toLowerCase().includes(this.query.trim().toLowerCase())
  }

  destination(): string {
    if (!this.draft.threadId) return languageLabel(this.locale,'new-thread','新会话')
    return this.threads.find((row: Thread) => row.id === this.draft.threadId)?.title || '原会话不可用'
  }

  @Builder
  picker() {
    this.filterBox()
    if (this.pageMode === 'project') {
      ForEach(this.projects.filter((p: Project) => !p.archivedAt && this.matches(p.title)), (p: Project) => {
        this.choice(p.title, p.id === this.draft.projectId, () => this.selectProject(p))
      }, (p: Project) => p.id)
    } else if (this.pageMode === 'thread') {
      this.choice(languageLabel(this.locale,'new-thread','新会话'), !this.draft.threadId, () => {
        this.draft.threadId = ''
        this.dirty = true
        this.setPage('edit')
      })
      ForEach(this.threads.filter((t: Thread) => t.projectId === this.draft.projectId && !t.archivedAt &&
        !t.deletedAt && this.matches(t.title)), (t: Thread) => {
        this.choice(t.title, t.id === this.draft.threadId, () => {
          this.draft.threadId = t.id
          this.draft.model = t.modelSelection
          this.dirty = true
          this.setPage('edit')
        })
      }, (t: Thread) => t.id)
    } else if (this.pageMode === 'model') {
      ForEach(this.models.filter((m: Model) => this.matches(m.instanceId + ' ' + m.model)), (m: Model) => {
        this.choice(m.instanceId + ' · ' + m.model,
          m.instanceId === this.draft.model?.instanceId && m.model === this.draft.model?.model, () => {
            this.draft.model = m
            this.dirty = true
            this.setPage('edit')
          })
      }, (m: Model) => JSON.stringify([m.instanceId,m.model]))
      if (!this.models.length) { Text('此环境未列出可用模型').fontColor(grey) }
    } else if (this.pageMode === 'branch') {
      if (this.refsLoading) { Text('正在读取分支…').fontColor(grey) }
      if (this.refsStatus) {
        Text(this.refsStatus).fontColor(amber)
        Button('重新读取').onClick(() => this.listRefs(false))
      }
      ForEach(this.refs.filter((ref: GitRef) => this.matches(ref.name)), (ref: GitRef) => {
        this.choice(ref.name, ref.name === this.draft.baseRef, () => {
          this.draft.workspaceType = 'worktree'
          this.draft.baseRef = ref.name
          this.dirty = true
          this.setPage('edit')
        })
      }, (ref: GitRef) => ref.name + ':' + String(ref.isRemote))
      if (this.nextCursor !== null) {
        Button('加载更多分支').enabled(!this.refsLoading).onClick(() => this.listRefs(true))
      } else if (!this.refsLoading && !this.refsStatus && !this.refs.some((ref: GitRef) => this.matches(ref.name))) {
        Text('没有匹配的分支').fontColor(grey)
      }
    }
  }

  @Builder
  edit() {
    if (this.editError()) { Text(this.editError()).fontSize(14).fontColor(amber) }
    Column({space: 10}) {
      TextInput({text:this.draft.title,placeholder:languageLabel(this.locale,'task-name','名称')}).fontColor(ink).backgroundColor(fill)
        .onChange((text: string) => { this.draft.title = text; this.dirty = true })
      TextArea({text:this.draft.prompt,placeholder:languageLabel(this.locale,'task-prompt','任务提示词')}).fontColor(ink).backgroundColor(fill)
        .height(120).onChange((text: string) => { this.draft.prompt = text; this.dirty = true })
      this.choice('项目 · ' + (this.projects.find((p: Project) => p.id === this.draft.projectId)?.title || languageLabel(this.locale,'pick-project','选择项目')),
        false, () => this.setPage('project'))
      this.choice('目标 · ' + this.destination(), false, () => this.setPage('thread'))
      if (!this.draft.threadId) {
        this.choice('项目根目录', this.draft.workspaceType === 'root', () => {
          this.draft.workspaceType = 'root'
          this.draft.baseRef = ''
          this.dirty = true
        })
        this.choice('工作树 · ' + (this.draft.baseRef || '选择基准分支'), this.draft.workspaceType === 'worktree', () => {
          this.setPage('branch')
          this.listRefs(false)
        })
      }
      this.choice('模型 · ' + (this.draft.model?.model || '选择模型'), false, () => this.setPage('model'))
      Text(this.draft.scheduleType === 'once' ? '计划 · 本机时间' : '计划 · ' + this.timeZone).fontSize(14).fontColor(grey)
      Row({space: 6}) {
        Button(languageLabel(this.locale,'interval','间隔')).layoutWeight(1).backgroundColor(this.draft.scheduleType === 'interval' ? accent : fill)
          .fontColor(this.draft.scheduleType === 'interval' ? paper : ink)
          .onClick(() => { this.draft.scheduleType = 'interval'; this.dirty = true })
        Button('固定时间').layoutWeight(1).backgroundColor(this.draft.scheduleType === 'fixed_time' ? accent : fill)
          .fontColor(this.draft.scheduleType === 'fixed_time' ? paper : ink)
          .onClick(() => { this.draft.scheduleType = 'fixed_time'; this.dirty = true })
        if (this.grants.oneTimeSchedules || this.draft.original?.schedule.type === 'once') {
          Button(languageLabel(this.locale,'once','单次')).layoutWeight(1).backgroundColor(this.draft.scheduleType === 'once' ? accent : fill)
            .fontColor(this.draft.scheduleType === 'once' ? paper : ink)
            .onClick(() => {
              if (!this.draft.runAtLocal) this.draft.runAtLocal = localOnceTime(new Date(Date.now() + 3600000))
              this.draft.scheduleType = 'once'
              this.dirty = true
            })
        }
      }.width('100%')
      if (this.draft.scheduleType === 'interval') {
        Row({space:8}) {
          Text('每').fontColor(ink)
          TextInput({text:this.draft.minutes}).type(InputType.Number).fontColor(ink).layoutWeight(1)
            .onChange((value: string) => { this.draft.minutes = value; this.dirty = true })
          Text('分钟').fontColor(ink)
        }.width('100%')
      } else if (this.draft.scheduleType === 'fixed_time') {
        TextInput({text:this.draft.timeOfDay,placeholder:'HH:MM'}).fontColor(ink)
          .onChange((value: string) => { this.draft.timeOfDay = value; this.dirty = true })
        Text('按星期重复 · 不选表示每天').fontSize(13).fontColor(grey)
        Flex({wrap:FlexWrap.Wrap}) {
          ForEach(['日','一','二','三','四','五','六'], (day: string, index: number) => {
            Button(day).height(42).width('14%').padding(0)
              .backgroundColor(this.draft.weekdays.includes(index) ? accent : fill)
              .fontColor(this.draft.weekdays.includes(index) ? paper : ink)
              .onClick(() => {
                this.draft.weekdays = this.draft.weekdays.includes(index) ?
                  this.draft.weekdays.filter((d: number) => d !== index) : this.draft.weekdays.concat([index])
                this.dirty = true
              })
          }, (day: string) => day)
        }.width('100%')
      } else if (this.draft.scheduleType === 'once') {
        TextInput({text:this.draft.runAtLocal,placeholder:'YYYY-MM-DD HH:MM'}).fontColor(ink)
          .onChange((value: string) => { this.draft.runAtLocal = value; this.dirty = true })
        Text('按本机时区输入日期与时间，格式为 YYYY-MM-DD HH:MM').fontSize(13).fontColor(grey)
      } else if (this.draft.original) {
        Text(scheduledLabel(this.draft.original.schedule)).fontColor(ink)
      }
      this.choice('启用定时任务', this.draft.enabled, () => {
        this.draft.enabled = !this.draft.enabled
        this.dirty = true
      })
      Text('执行权限 · ' + (this.draft.original?.runtimeMode ?? 'approval-required')).fontSize(13).fontColor(grey)
    }.width('100%').alignItems(HorizontalAlign.Start).enabled(!this.saving && !this.editError())
    if (this.errorText) { Text(this.errorText).fontSize(14).fontColor(amber) }
    Button(this.saving ? languageLabel(this.locale,'saving','保存中…') : languageLabel(this.locale,'save-task','保存到 Studio')).width('100%')
      .enabled(!this.saving && !this.editError() && this.dirty && this.changed()).onClick(() => this.confirm())
  }

  @Builder
  taskList() {
    if (this.status) { Text(this.status).fontColor(grey).fontSize(14) }
    Row({space:8}) {
      Button(languageLabel(this.locale,'refresh','刷新')).enabled(this.online).onClick(() => this.reload())
      Button(languageLabel(this.locale,'new-task','新建任务')).enabled(this.ready && this.writable && this.projects.some((p: Project) => !p.archivedAt))
        .onClick(() => this.begin())
    }
    if (this.ready) {
      this.filterBox()
      if (!this.tasks.length) { Text('当前环境还没有定时任务').fontColor(grey) }
      ForEach(this.tasks.filter((task: ScheduledEntry) => this.matches(task.title)), (task: ScheduledEntry) => {
        Column({space:5}) {
          Text(task.title).fontSize(16).fontColor(ink)
          Text(scheduledLabel(task.schedule) + ' · ' + taskStatus(task)).fontSize(13).fontColor(grey)
          if (task.nextRunAt) {
            Text('下次运行 · ' + new Date(task.nextRunAt).toLocaleString()).fontSize(13).fontColor(grey)
          }
        }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(fill).padding(12).borderRadius(12)
          .onClick(() => this.begin(task))
      }, (task: ScheduledEntry) => task.id + ':' + task.updatedAt + ':' + taskStatus(task))
    }
  }

  build() {
    Column({space:10}) {
      if (this.pageMode === 'list') {
        this.taskList()
      } else {
        Button(this.pageMode === 'edit' ? '‹ 返回任务列表' : '‹ 返回编辑器')
          .enabled(!this.saving).fontColor(accent).backgroundColor(fill).onClick(() => this.back())
        if (this.pageMode === 'edit') { this.edit() }
        else { this.picker() }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
