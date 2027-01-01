import { util } from '@kit.ArkTS'
import { access, Access, changes, choiceKey, applied, selectionText, reviewInput,
  position, Person, ReviewInput, InlineDraft, commitInput, ReviewMethods } from './ReviewActions'
import { toggleFilter } from './ReviewData'
import { subscribe, sessionPermissions, describe } from '../Studio'
import { markdownLink } from '../Markdown'
import { StatusFile, RepoStatus, repoSummary, PatchLine, patchLines } from './ReviewData'
import { Session } from '../Wire'
import { studioRead, studioPrDiff } from '../Studio'
import { ReviewRef, ReviewResult, ReviewItem, BranchQuery, BranchResult, PreviewQuery, PatchFile,
  checkDetail, sourceRef, reviewQuery, commentPage, itemText, patchFiles } from './ReviewData'

interface LinkCapabilities { threadPullRequests?:boolean; threadPullRequestWatch?:boolean }
interface LinkEnvironment { capabilities?:LinkCapabilities }
interface LinkCommand {
  type:string; commandId:string; threadId:string; host:string; repository:string; number:number
  source?:string; url?:string; watching?:boolean
}
interface RefInput { cwd:string; refName:string; switchRef?:boolean }
interface ProgressBranch { name?:string }
interface ProgressResult { action:string; branch?:ProgressBranch }
interface ProgressEvent {
  actionId:string; cwd:string; action:string; kind:string; message?:string; createdBranch?:string; result?:ProgressResult
}
interface IssueStateResult { state?:ReviewItem }
interface TurnInput { threadId:string; fromTurnCount:number; toTurnCount:number }
interface RepoQuery { cwd:string }
interface ScopeQuery { projectId: string; tracker?: string; host?: string; scope?: string; query?: string }
interface Visit { title: string; data: ReviewResult; ref: ReviewRef; rows: ReviewItem[]; files: PatchFile[];
  filter: string; offset: number; selected: ReviewItem; cursor: number }

const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const accent = $r('app.color.ui_accent')
const paper = $r('app.color.ui_canvas')

@Component
export struct ReviewPanel {
  @Prop session: Session
  @Prop projectId: string
  @Prop source: string
  @Prop threadId: string = ''
  @Prop cwd: string = ''
  @Prop links: string = '[]'
  close: () => void = () => {}
  backHandler: (callback: () => void) => void = () => {}
  @BuilderParam renderBody: (value:string) => void = this.plainBody
  openSource: (url:string) => void = () => {}
  @State status: RepoStatus | undefined = undefined
  @State lines: PatchLine[] = []
  @State lineQuery: string = ''
  @State target: number = -1
  @State lineError: string = ''
  private lineScroll: Scroller = new Scroller()
  @State title: string = ''
  @State data: ReviewResult = {projectId:''}
  @State ref: ReviewRef = {projectId:''}
  @State rows: ReviewItem[] = []
  @State files: PatchFile[] = []
  @State selected: ReviewItem = {}
  @State filter: string = ''
  @State busy: boolean = false
  @State error: string = ''
  @State cursor: number = -1
  private scroller: Scroller = new Scroller()
  private visits: Visit[] = []
  private revision: number = 0
  private lastQuery: string = ''
  private retry: () => void = () => {}

  @Prop reviewTurns:number[] = []
  quoteReview:(value:string) => void = () => {}
  syncReviewBranch:(branch:string) => Promise<void> = async () => {}
  @State scopes:string[] = []
  @State mayLink:boolean = false
  @State mayWatch:boolean = false
  @State linkedRows:ReviewItem[] = []
  @State watches:string[] = []

  @State rights:Access = access([],{projectId:''})
  @State dialog:string = ''
  @State textValue:string = ''
  @State actionError:string = ''
  @State applying:boolean = false
  @State choices:string[] = []
  @State candidates:ReviewItem[] = []
  @State inlineNotes:InlineDraft[] = []
  @State first:number = -1
  @State last:number = -1
  @State collapsed:string[] = []
  @State quote:string = ''
  @State verification:string = ''
  @State commitText:string = ''
  @State paths:string[] = []
  @State operation:string = ''
  @State branch:string = ''
  @State turn:number = 0
  @State turnQuery:string = ''
  @State publicComment:boolean = false
  @State verdict:string = ''
  @State inlineIndex:number = -1
  private draftKey:string = ''
  private drafts:Map<string,string> = new Map()
  private frozenHead:string = ''
  private forceRefresh:boolean = false
  private release:() => void = () => {}

  async permissions():Promise<void> {
    try {
      this.scopes = await sessionPermissions(this.session)
      if (this.threadId && this.scopes.includes('orchestration:operate')) {
        const environment = await describe(this.session) as Object as LinkEnvironment
        this.mayLink = environment.capabilities?.threadPullRequests === true
        this.mayWatch = environment.capabilities?.threadPullRequestWatch === true
      }
    } catch { this.scopes = []; this.mayLink = false; this.mayWatch = false }
    this.rights = access(this.scopes,this.detailData())
  }

  form(label:string,initial:string = ''):void {
    if (this.applying || this.busy) return
    this.dialog = label
    this.scroller.scrollTo({xOffset:0,yOffset:0})
    this.draftKey = JSON.stringify(this.ref) + ':' + this.selected.id + ':' + label
    this.textValue = ['编辑标题','编辑描述','发表评论','回复讨论','提交评审'].includes(label) ?
      this.drafts.get(this.draftKey) ?? initial : initial
    this.publicComment = false
    this.actionError = ''
  }

  async perform(work:()=>Promise<void>):Promise<void> {
    if (this.applying || this.busy) return
    this.applying = true
    this.actionError = ''
    const generation = this.revision
    try {
      const scopes = await sessionPermissions(this.session)
      if (this.revision !== generation) return
      if (['关联请求','监视请求','取消关联'].includes(this.dialog)) {
        if (!scopes.includes('orchestration:operate')) throw new Error('当前会话没有操作权限')
        await this.changeLink()
        return
      }
      if (!scopes.includes('source-control:write') && this.dialog !== '生成导读') throw new Error('当前配对无写入权限')
      if (this.dialog === '生成导读' && !scopes.includes('orchestration:operate')) throw new Error('无权生成导读')
      this.scopes = scopes
      this.rights = access(scopes,this.detailData())
      await work()
    } catch (err) {
      if (this.revision === generation) this.actionError = (err as Error).message || '操作失败，请刷新核对'
    } finally { this.applying = false }
  }

  async saveForm():Promise<void> {
    const label = this.dialog
    const input:ReviewInput = sourceRef(this.ref,this.projectId)
    const text = this.textValue
    const issue = !!this.ref.key
    let method = ''
    if ((label === '编辑标题' || label === '编辑描述') && this.rights.edit) {
      if (label === '编辑标题') {
        if (!text.trim() || text.trim() === this.data.title) throw new Error('请输入新标题')
        input.title = text.trim()
      } else input.body = text
      method = issue ? ReviewMethods.issues_update : ReviewMethods.pullRequests_update
    } else if (label === '发表评论' && this.rights.comment) {
      if (!text.trim()) throw new Error('请输入评论')
      input.body = text
      if (issue && this.data.commentAudiences) input.audience = this.publicComment ? 'public' : 'internal'
      method = issue ? ReviewMethods.issues_comment : ReviewMethods.pullRequests_comment
    } else if (label === '修改状态' && this.rights.state) {
      if (!this.data.states?.some((row:ReviewItem) => row.name === text)) throw new Error('状态已变化')
      input.state = text
      method = ReviewMethods.issues_setState
    } else if (label === '合并请求' && this.rights.merge.includes(text)) {
      if (!this.data.headSha || !this.rights.merge.includes(text)) throw new Error('请刷新后重新选择合并方式')
      input.action = 'merge'
      input.expectedHeadSha = this.data.headSha
      input.mergeMethod = text
      method = ReviewMethods.pullRequests_runAction
    } else if (label === '提交评审') {
      const refresh:ReviewInput = sourceRef(this.ref,this.projectId)
      refresh.refresh = true
      const latest = await studioRead(this.session,'pullRequests.detail',refresh) as ReviewResult
      checkDetail(this.ref,latest)
      const review = reviewInput(this.ref,access(this.scopes,latest),this.verdict,text,
        this.inlineNotes,this.frozenHead,latest.headSha || '',latest.provider || '')
      await studioRead(this.session,ReviewMethods.pullRequests_submitReview,review)
      this.inlineNotes = []
    } else if (label === '回复讨论' && this.rights.reply && this.selected.id) {
      if (!text.trim()) throw new Error('请输入回复')
      input.threadId = this.selected.id
      input.body = text
      method = ReviewMethods.pullRequests_replyToThread
    } else if (label === '解决讨论' && this.rights.resolve && this.selected.canResolve !== false && this.selected.id) {
      input.threadId = this.selected.id
      input.resolved = !this.selected.isResolved
      method = ReviewMethods.pullRequests_setThreadResolution
    } else if (label === '生成导读') {
      method = ReviewMethods.pullRequests_generateReviewGuide
    } else if (label === '保存选择') {
      const updates = changes(this.ref,this.title,this.rights,this.candidates,this.choices)
      for (const change of updates) {
        await studioRead(this.session,change.method,change.input)
        this.candidates = this.candidates.map((row:ReviewItem) => {
          if (change.input.labels?.includes(row.name || '')) row.isApplied = change.input.applied
          if (change.input.reviewers?.some((person:Person) => person.id === row.id && person.kind === row.kind)) {
            row.isRequested = change.input.requested
          }
          return row
        })
      }
      this.dialog = ''
      this.applying = false
      // A picker saved its parent. Suppress the obsolete detail until the refreshed
      // read resolves, so neither reused ArkUI text nor a second tap can target old data.
      const parent = this.visits[this.visits.length-1]
      if (parent) {
        parent.data = {projectId:''}
        this.forceRefresh = true
      }
      this.back()
      return
    } else throw new Error('当前操作不可用')
    if (method) await studioRead(this.session,method,input)
    this.drafts.delete(this.draftKey)
    this.dialog = ''
    this.applying = false
    if (label === '回复讨论' || label === '解决讨论') this.back()
    if (label === '提交评审') {
      while (this.title !== 'PR' && this.visits.length) this.back()
    }
    // Markdown builders are keyed by parsed blocks and can otherwise reuse the content
    // that was visible when the form opened. Invalidate the old snapshot before reload.
    if (this.title === 'PR' || this.title === '问题') {
      this.data = {projectId:''}
      this.forceRefresh = true
    }
    this.load()
  }

  canPick():boolean {
    if (this.title === '审阅者') return this.rights.request
    if (this.title === '标签') return this.rights.labels
    return this.title === '负责人' && this.rights.assignees
  }

  toggleChoice(row:ReviewItem):void {
    const key = choiceKey(row,this.title)
    if (!key) return
    const one = this.title === '负责人' && ['linear','jira','azure-devops'].includes(this.ref.tracker || '')
    this.choices = toggleFilter(this.choices,key,!one,500)
  }

  selectLine(index:number):void {
    const row = this.lines[index]
    if (!row.oldLine && !row.newLine) return
    if (this.first >= 0 && this.last === this.first && this.first !== index) this.last = index
    else { this.first = index; this.last = index }
  }

  startInline(index:number):void {
    this.inlineIndex = index
    this.form('行内评论',index >= 0 ? this.inlineNotes[index].body : '')
    this.draftKey += ':' + this.selected.path + ':' + this.first + ':' + this.last + ':' + index
    this.textValue = this.drafts.get(this.draftKey) ?? (index >= 0 ? this.inlineNotes[index].body : '')
  }

  saveInline():void {
    if (!this.textValue.trim() || !this.rights.inline) { this.actionError = '请输入行内评论'; return }
    const next = this.inlineNotes.slice()
    if (this.inlineIndex >= 0) next[this.inlineIndex].body = this.textValue
    else {
      const begin = Math.min(this.first,this.last)
      const end = Math.max(this.first,this.last)
      if (!this.selected.path || !this.lines[begin] || !this.lines[end] ||
        this.lines.slice(begin,end+1).some((line:PatchLine) => !line.oldLine && !line.newLine)) {
        this.actionError = '请选择同一段差异中的连续代码行'
        return
      }
      const draft:InlineDraft = {path:this.selected.path || '',position:position(this.lines[end]),body:this.textValue}
      if (begin !== end) {
        if (!this.detailData().capabilities?.review?.rangeComment) { this.actionError = '当前仓库仅支持单行评论'; return }
        draft.startPosition = position(this.lines[begin])
      }
      next.push(draft)
    }
    this.inlineNotes = next
    this.first = -1
    this.drafts.delete(this.draftKey)
    this.dialog = ''
  }

  detailData():ReviewResult {
    if (this.title === 'PR' || this.title === '问题') return this.data
    for (let i=this.visits.length-1;i>=0;i--) {
      if (this.visits[i].title === 'PR' || this.visits[i].title === '问题') return this.visits[i].data
    }
    return {projectId:this.projectId}
  }

  chooseReview(verdict:string):void {
    this.verdict = verdict
    this.form('提交评审')
  }

  draftQuote():void {
    this.quote = selectionText(this.selected.path || '',this.lines,this.first,this.last)
    this.form('评审评论')
    this.textValue = ''
  }

  addQuote():void {
    this.quoteReview(this.quote + (this.textValue.trim() ? '\n' + this.textValue : ''))
    this.dialog = ''
    this.first = -1
    this.verification = '已加入会话草稿'
  }

  togglePath(path:string):void {
    this.paths = toggleFilter(this.paths,path,true,this.status?.workingTree.files.length || 0)
  }

  beginCommit():void {
    this.paths = (this.status?.workingTree.files || []).map((f:StatusFile) => f.path)
    this.branch = this.status?.refName || ''
    this.open('提交更改')
  }

  confirmGit(action:string):void {
    if (!this.status?.refName) return
    if (this.title !== '提交更改') this.branch = this.status.refName
    this.operation = action
    this.form('确认 Git 操作',action + ' · ' + this.branch)
  }

  async switchBranch(name:string,create:boolean):Promise<void> {
    if (!name.trim() || !this.scopes.includes('orchestration:operate')) throw new Error('请检查分支名称及会话权限')
    const input:RefInput = {cwd:this.cwd,refName:name.trim()}
    if (create) input.switchRef = true
    const result = await studioRead(this.session,create ? ReviewMethods.vcs_createRef : ReviewMethods.vcs_switchRef,input) as RefInput
    this.dialog = ''
    this.applying = false
    this.back()
    if (!result.refName) { this.error = '未返回切换后的分支，请刷新'; return }
    try { await this.syncReviewBranch(result.refName) }
    catch { this.verification = '已切换到 ' + result.refName + '，会话分支同步失败' }
    this.load()
  }

  async runGit(feature:boolean):Promise<void> {
    if (!this.status) throw new Error('缺少 Git 状态')
    const input = commitInput(this.status,this.branch,this.cwd,this.operation,util.generateRandomUUID(),
      this.commitText,this.paths,feature,access(this.scopes,this.data))
    await new Promise<void>((resolve,reject) => {
      const timeout = setTimeout(() => {
        this.release()
        reject(new Error('操作结果未确认，请刷新 Git 状态后核对'))
      },180000)
      this.release = subscribe(this.session,'git.runStackedAction',input,(value:Object) => {
        const event = value as ProgressEvent
        if (event.actionId !== input.actionId || event.cwd !== input.cwd || event.action !== input.action) return
        if (event.kind !== 'action_failed' && event.kind !== 'action_finished') return
        clearTimeout(timeout)
        this.release()
        if (event.kind === 'action_failed') {
          if (event.createdBranch) this.syncReviewBranch(event.createdBranch).catch(() => {})
          reject(new Error(event.message || 'Git 操作失败'))
        } else if (event.result?.action === this.operation) {
          if (event.result.branch?.name) {
            this.syncReviewBranch(event.result.branch.name).then(() => resolve())
              .catch(() => { this.verification = '操作完成，会话分支同步失败'; resolve() })
          } else resolve()
        } else reject(new Error('Git 回执不匹配，请刷新核对'))
      },() => { clearTimeout(timeout); reject(new Error('未收到 Git 结果，请先检查状态')) })
    })
    this.commitText = ''
    this.paths = []
    this.dialog = ''
    if (this.verification.includes('同步失败')) {
      this.applying = false
      while (this.title !== 'Git' && this.visits.length) this.back()
      this.load()
    } else this.close()
  }


  @Builder
  detailsMenu() {
    if (this.rights.edit) {
      this.link('编辑标题',() => this.form('编辑标题',this.data.title || ''))
      this.link('编辑描述',() => this.form('编辑描述',this.data.body || ''))
    }
    if (this.rights.comment) { this.link('发表评论',() => this.form('发表评论')) }
    if (this.ref.key && this.rights.state) {
      ForEach(this.data.states || [],(state:ReviewItem) => {
        if (state.name && state.name !== this.issueState()) {
          this.link('更改状态 · ' + state.name,() => this.form('修改状态',state.name))
        }
      })
    } else if (!this.ref.key) {
      this.verdictLinks()
      ForEach(this.rights.merge,(method:string) => {
        this.link('合并 · ' + method,() => this.form('合并请求',method))
      })
    }
  }

  issueState():string {
    return this.data.state || ''
  }

  @Builder
  verdictLinks() {
    ForEach(this.rights.verdicts,(value:string) => {
      this.link(value === 'approve' ? '批准' : value === 'request-changes' ? '请求修改' :
        '撰写评审 · ' + this.inlineNotes.length + ' 条行内评论',() => this.chooseReview(value))
    })
  }

  @Builder
  formView() {
    Text(this.dialog).fontSize(20).fontWeight(FontWeight.Bold).fontColor(ink)
    this.note(this.data.title || this.selected.path || this.ref.repository || this.cwd)
    if (this.dialog === '提交评审') {
      this.note(this.verdict + ' · ' + this.frozenHead.slice(0,10))
      ForEach(this.inlineNotes,(draft:InlineDraft,index:number) => {
        this.link(draft.path + ':' + (draft.position.newLine || draft.position.oldLine) + ' · ' + draft.body,() => {
          this.dialog = ''
          this.startInline(index)
        })
      })
    }
    if (this.dialog === '行内评论' && this.inlineIndex >= 0) {
      this.link('删除草稿',() => {
        this.inlineNotes = this.inlineNotes.filter((d:InlineDraft,i:number) => i !== this.inlineIndex)
        this.dialog = ''
      })
    }
    if (this.dialog === '评审评论') { this.note(this.quote) }
    if (this.dialog === '发表评论' && this.data.commentAudiences) {
      this.link(this.publicComment ? '所有人可见 · 切为内部备注' : '内部备注 · 改为公开',() => {
        this.publicComment = !this.publicComment
      })
    }
    if (this.dialog === '确认 Git 操作') {
      this.note(this.textValue + (this.status?.isDefaultRef ? ' · 默认分支' : ''))
      this.note(this.commitText)
      if (this.operation.startsWith('commit')) { this.note(this.paths.join('\n')) }
      if (this.status?.isDefaultRef) { this.note('此操作将直接影响默认分支 ' + this.branch) }
      this.link('在 ' + this.branch + ' 上执行 ' + this.operation,() => this.perform(() => this.runGit(false)))
      if (this.rights.operate && this.operation.startsWith('commit')) {
        this.link('新建功能分支并执行',() => this.perform(() => this.runGit(true)))
      }
    } else if (this.dialog === '切换分支') {
      this.link('切换到 ' + this.textValue,() => this.perform(() => this.switchBranch(this.textValue,false)))
    } else if (this.dialog === '创建分支') {
      TextInput({placeholder:'分支名称',text:this.textValue}).onChange((v:string) => { this.textValue = v })
      this.link('创建并切换',() => this.perform(() => this.switchBranch(this.textValue,true)))
    } else {
      if (['监视请求','取消关联','解决讨论','修改状态','生成导读','保存选择','合并请求'].includes(this.dialog)) {
        this.note(this.dialog === '解决讨论' ? (this.selected.isResolved ? '重新打开讨论' : '标记为已解决') : this.textValue)
      } else {
        TextArea({text:this.textValue,placeholder:'填写内容'}).height(168).maxLength(this.dialog === '编辑标题' ? 1024 : 65536)
          .onChange((v:string) => { this.textValue = v; this.drafts.set(this.draftKey,v) })
      }
      if (this.dialog === '评审评论') {
        this.link('引用到会话',() => this.addQuote())
        if (this.textValue.trim()) { this.link('添加到下条消息',() => this.addQuote()) }
      } else if (this.dialog === '行内评论') {
        this.link('保存行内草稿',() => this.saveInline())
      } else {
        this.link('确认' + this.dialog,() => this.perform(() => this.saveForm()))
      }
    }
    if (!this.applying) { this.link('取消',() => { this.dialog = ''; this.actionError = '' }) }
  }

  @Builder
  gitActions() {
    if (this.status?.pr?.url && markdownLink(this.status?.pr?.url || '')) {
      this.link('打开 #' + this.status?.pr?.number + ' ' + this.status?.pr?.title,
        () => this.openSource(this.status?.pr?.url || ''))
    }
    if (this.rights.write && this.status?.refName) {
      if (this.status?.hasWorkingTreeChanges && !this.status?.workingTree.filesOmitted) {
        this.link('提交更改',() => this.beginCommit())
      }
      if (this.status?.aheadCount || !this.status?.hasUpstream) {
        this.link('推送到远端',() => this.confirmGit('push'))
      }
      if (!this.status?.pr && this.status?.hasUpstream && !this.status?.isDefaultRef) {
        this.link('创建 PR',() => this.confirmGit('create_pr'))
      }
    }
  }

  @Builder
  commitView() {
    Text(this.branch + ' · 已选 ' + this.paths.length + ' 个文件').fontSize(14).fontColor(grey).width('100%')
    TextArea({text:this.commitText,placeholder:'提交说明（可选）'}).height(128).maxLength(10000)
      .onChange((v:string) => { this.commitText = v })
    Text(this.paths.length === this.status?.workingTree.files.length ? '清空选择' : '全选')
      .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
      .onClick(() => {
        this.paths = this.paths.length === this.status?.workingTree.files.length ? [] :
          (this.status?.workingTree.files || []).map((f:StatusFile) => f.path)
      })
    ForEach(this.status?.workingTree.files || [],(file:StatusFile) => {
      Text((this.paths.includes(file.path) ? '✓ ' : '○ ') + file.path + ' · +' + file.insertions +
        ' −' + file.deletions).fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
        .id('review-commit-path:' + file.path).onClick(() => this.togglePath(file.path))
    },(file:StatusFile) => file.path + ':' + this.paths.includes(file.path))
    if (this.paths.length) {
      this.link('提交',() => this.confirmGit('commit'))
      this.link('提交并推送',() => this.confirmGit('commit_push'))
      if (!this.status?.pr) { this.link('提交、推送并创建 PR',() => this.confirmGit('commit_push_pr')) }
    }
  }

  @Builder
  candidateView() {
    if (this.canPick()) {
      Text('已选 · ' + this.choices.join('、')).fontColor(grey).fontSize(14).width('100%')
      this.link('保存选择',() => this.form('保存选择',this.choices.join('、') || '清空选择'))
    }
    if (this.title === '分支' && this.rights.write && this.rights.operate) {
      this.link('创建分支',() => this.form('创建分支',this.filter))
    }
    ForEach(this.visible(this.rows),(row:ReviewItem) => {
      if (this.canPick()) {
        Text((this.choices.includes(choiceKey(row,this.title)) ? '✓ ' : '○ ') + itemText(row))
          .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
          .onClick(() => this.toggleChoice(row))
      } else if (this.title === '分支' && this.rights.write && this.rights.operate && !row.current) {
        this.link(itemText(row),() => this.form('切换分支',row.name || ''))
      } else {
        this.note((row.current || row.isApplied || row.isRequested ? '✓ ' : '') + itemText(row))
      }
    },(row:ReviewItem) => this.title + ':' + choiceKey(row,this.title) + ':' + itemText(row) + ':' +
      this.choices.includes(choiceKey(row,this.title)) + ':' + this.canPick() + ':' + row.current + ':' + applied(row))
  }


  aboutToAppear(): void {
    this.permissions()
    try {
      this.linkedRows = JSON.parse(this.links || '[]') as ReviewItem[]
      this.watches = this.linkedRows.filter((r:ReviewItem) => !!r.watch).map((r:ReviewItem) => this.linkKey(r))
    } catch { this.linkedRows = [] }
    this.backHandler(() => this.back())
    if (this.source) {
      try {
        this.ref = sourceRef(JSON.parse(this.source) as ReviewRef,this.projectId)
        this.title = this.ref.key ? '问题' : 'PR'
        this.load()
      } catch { this.error = '无法识别项目引用' }
    } else {
      this.title = 'Git'
      if (this.cwd) this.load()
    }
  }

  aboutToDisappear(): void { this.revision++; this.release() }

  back(): void {
    if (this.applying) return
    this.actionError = ''
    if (this.dialog) { this.dialog = ''; return }
    this.first = -1
    this.last = -1
    this.revision++
    this.busy = false
    this.error = ''
    const old = this.visits.pop()
    if (!old) { this.close(); return }
    this.title = old.title
    if (old.title === '文件') {
      this.selected = old.selected
      this.lines = patchLines(this.selected.diff || '')
    }
    this.lastQuery = old.filter.trim()
    this.retry = () => this.load()
    this.data = old.data
    this.ref = old.ref
    this.rights = access(this.scopes,this.detailData())
    if (this.title === 'PR' && !this.inlineNotes.length) this.frozenHead = this.data.headSha || ''
    this.rows = old.rows
    this.files = old.files
    this.filter = old.filter
    this.selected = old.selected
    this.cursor = old.cursor
    const generation = this.revision
    setTimeout(() => {
      if (generation === this.revision) this.scroller.scrollTo({xOffset:0,yOffset:old.offset})
    },32)
    if (!this.data.projectId && (this.title !== 'Git' || this.cwd)) this.load()
  }

  open(title: string, item: ReviewItem = {}, reference?: ReviewRef): void {
    if (this.applying || this.dialog || this.busy) return
    if (title === '标签' || title === '负责人' || title === '审阅者') {
      this.candidates = []
      const held = title === '标签' ? this.data.labels : this.data.assignees
      this.choices = this.ref.key ? (held || []).map((r:ReviewItem) => choiceKey(r,title)) : []
    }
    if (title === 'PR' || title === '问题') {
      this.inlineNotes = []
      this.frozenHead = ''
    }
    this.collapsed = []
    this.actionError = ''
    this.visits.push({title:this.title,data:this.data,ref:this.ref,rows:this.rows,files:this.files,
      filter:this.filter,offset:this.scroller.currentOffset()?.yOffset || 0,selected:this.selected,cursor:this.cursor})
    this.revision++
    this.title = title
    this.data = {projectId:''}
    this.rows = []
    this.selected = item
    this.files = []
    this.cursor = -1
    this.filter = ''
    this.error = ''
    this.busy = false
    this.scroller.scrollTo({xOffset:0,yOffset:0})
    if (reference) this.ref = reference
    if (title === '提交更改') {
      this.data = {projectId:this.projectId}
    } else if (title === '文件') {
      this.data = {projectId:this.projectId}
      this.files = this.visits[this.visits.length - 1].files.filter((f:PatchFile) => !f.withheld && f.path.toLowerCase().includes(this.visits[this.visits.length - 1].filter.trim().toLowerCase()))
      this.showPatch({path:item.path || '',patch:item.diff || ''})
    } else if (title === '导读章节' || title === '讨论') {
      this.data = {projectId:this.projectId,nextCursor:item.nextCommentsCursor}
      this.rows = item.comments || []
    } else if (title === '关联 PR') {
      this.data = {projectId:this.projectId}
      const linked = this.linkedRows
      this.rows = linked.filter((r:ReviewItem) => r.snapshot?.state === 'open')
        .concat(linked.filter((r:ReviewItem) => r.snapshot?.state !== 'open'))
    } else this.load()
  }

  linkKey(row:ReviewItem):string {
    return (row.host || '') + '/' + row.repository + '#' + row.number
  }

  async changeLink():Promise<void> {
    const label = this.dialog
    const linking = label === '关联请求'
    const watching = label === '监视请求'
    let row = this.selected
    if (linking) {
      const match = /^https:\/\/([a-zA-Z0-9.-]+)\/([a-zA-Z0-9_.-]+\/[a-zA-Z0-9_.-]+)\/pull\/(\d+)\/?$/.exec(this.textValue.trim())
      if (!match || Number(match[3]) <= 0 || !Number.isSafeInteger(Number(match[3]))) {
        throw new Error('请输入完整的 PR 网页地址')
      }
      row = {host:match[1].toLowerCase(),repository:match[2],number:Number(match[3]),url:this.textValue.trim()}
    }
    if (!this.threadId || !row.host || !row.repository || !row.number || !(watching ? this.mayWatch : this.mayLink)) {
      throw new Error('当前服务器不支持此操作')
    }
    const input:LinkCommand = {type:'thread.pull-request.' + (linking ? 'link' : watching ? 'watch' : 'unlink'),
      commandId:util.generateRandomUUID(),threadId:this.threadId,host:row.host,repository:row.repository,number:row.number}
    if (linking) { input.source = 'manual'; input.url = row.url }
    const key = this.linkKey(row)
    if (watching) input.watching = !this.watches.includes(key)
    await studioRead(this.session,'orchestration.dispatchCommand',input)
    if (watching) this.watches = toggleFilter(this.watches,key,true,this.rows.length)
    else {
      this.rows = this.rows.filter((item:ReviewItem) => this.linkKey(item) !== key)
      if (linking) this.rows = [row].concat(this.rows)
      this.linkedRows = this.rows.slice()
    }
    this.drafts.delete(this.draftKey)
    this.dialog = ''
  }

  openPR(row: ReviewItem): void {
    const ref: ReviewRef = {projectId:this.projectId,repository:row.repository,number:row.number,
      host:row.host || (this.ref.tracker === 'github' || this.ref.tracker === 'gitlab' ? this.ref.host : undefined)}
    if (ref.repository && ref.number) this.open('PR',{},sourceRef(ref,this.projectId))
  }

  async load(more: boolean = false): Promise<void> {
    const generation = ++this.revision
    this.busy = true
    this.error = ''
    this.retry = () => { this.load(more) }
    const page = this.title
    const ref = this.ref
    const query = this.filter.trim()
    if (page === '分支' && query !== this.lastQuery) {
      more = false
      this.cursor = -1
      this.rows = []
    }
    this.lastQuery = query
    const cursor = more ? this.data.nextCursor || '' : ''
    try {
      let data: ReviewResult = {projectId:this.projectId}
      let rows: ReviewItem[] = []
      let files: PatchFile[] = []
      let next = -1
      if (page === 'PR' || page === '问题') {
        const request:ReviewInput = sourceRef(ref,this.projectId)
        if (this.data.title || this.forceRefresh) request.refresh = true
        data = await studioRead(this.session,ref.key ? 'issues.detail' : 'pullRequests.detail',request) as ReviewResult
        checkDetail(ref,data)
        if (ref.key) {
          const issue = data as Object as IssueStateResult
          data.state = issue.state?.name || ''
        }
        if (generation === this.revision) {
          this.forceRefresh = false
          this.rights = access(this.scopes,data)
          if (!this.inlineNotes.length) this.frozenHead = data.headSha || ''
        }
        data.nextCursor = data.commentsCursor
        rows = data.comments || []
      } else if (page === '讨论') {
        data = await studioRead(this.session,'pullRequests.threadComments',
          reviewQuery(ref,cursor,this.selected.id)) as ReviewResult
        rows = commentPage(this.rows,data.comments || [],false)
      } else if (page === '动态') {
        data = await studioRead(this.session,'pullRequests.activity',ref) as ReviewResult
        rows = (data.reviewThreads || []).concat(data.overviewThreads || [])
      } else if (page === '审查导读') {
        data = await studioRead(this.session,'pullRequests.reviewGuide',ref) as ReviewResult
        rows = data.guide?.stops || []
      } else if (page === '更改文件' || page === '指定文件') {
        data = await studioPrDiff(this.session,reviewQuery(ref,cursor,'','',page === '指定文件' ? this.selected.path : '')) as ReviewResult
        if (typeof data.patch !== 'string') throw new Error('差异格式有误')
        files = (more ? this.files : []).concat(patchFiles(data.patch))
        for (const omitted of data.omittedFileStats || []) {
          if (omitted.path) files.push({path:omitted.path,patch:'',withheld:true})
        }
        if (more) {
          data.withheldFilesReadable = this.data.withheldFilesReadable
          data.truncated = data.truncated || this.data.truncated
        }
      } else if (page === '审阅者' || page === '标签' || page === '负责人') {
        if (ref.key) {
          const scope: ScopeQuery = {projectId:ref.projectId,tracker:ref.tracker,host:ref.host,scope:ref.scope}
          if (page === '负责人' && query) scope.query = query
          data = await studioRead(this.session,'issues.candidates',scope) as ReviewResult
          rows = (page === '标签' ? data.labels : data.assignees) || []
        } else {
          data = await studioRead(this.session,page === '标签' ? 'pullRequests.labelCandidates' :
            'pullRequests.reviewerCandidates',reviewQuery(ref,'','',page === '审阅者' ? query : '')) as ReviewResult
          rows = data.candidates || []
        }
      } else if (page === 'Git') {
        const statusQuery: RepoQuery = {cwd:this.cwd}
        const status = await studioRead(this.session,'vcs.refreshStatus',statusQuery) as RepoStatus
        if (generation !== this.revision) return
        if (typeof status.isRepo !== 'boolean' || (status.isRepo && !status.workingTree)) {
          throw new Error('Studio 未返回完整 Git 状态')
        }
        this.status = status
      } else if (page === '分支') {
        const input: BranchQuery = {cwd:this.cwd,limit:100,refKind:'local'}
        if (query) input.query = query
        if (more && this.cursor >= 0) input.cursor = this.cursor
        const branches = await studioRead(this.session,'vcs.listRefs',input) as BranchResult
        if (!branches.isRepo) throw new Error('当前目录不是 Git 仓库')
        rows = (more ? this.rows : []).concat(branches.refs)
        next = branches.nextCursor ?? -1
      } else if (page === '轮次更改') {
        const range:TurnInput = {threadId:this.threadId,fromTurnCount:this.turn-1,toTurnCount:this.turn}
        data = await studioRead(this.session,'orchestration.getTurnDiff',range) as ReviewResult
        if (data.threadId !== this.threadId || data.toTurnCount !== this.turn || data.fromTurnCount !== this.turn-1) {
          throw new Error('轮次不匹配')
        }
        files = patchFiles(data.diff || '')
        for (const repo of data.repositories || []) {
          files = files.concat(patchFiles(repo.diff || ''))
        }
      } else if (page === '工作区更改' || page === '分支更改') {
        const preview: PreviewQuery = {cwd:this.cwd,sourceKind:page === '工作区更改' ? 'working-tree' : 'branch-range',
          ignoreWhitespace:false}
        data = await studioRead(this.session,'review.getDiffPreview',preview) as ReviewResult
        for (const source of data.sources || []) {
          files = files.concat(patchFiles(source.diff || ''))
          if (source.truncated) data.truncated = true
        }
      }
      if (generation !== this.revision) return
      if (page === '标签' || page === '审阅者' || page === '负责人') {
        for (const row of rows) {
          const key = choiceKey(row,page)
          if (!key || this.candidates.some((r:ReviewItem) => choiceKey(r,page) === key)) continue
          this.candidates = this.candidates.concat([row])
          if (!ref.key && applied(row)) this.choices = this.choices.concat([key])
        }
      }
      data.projectId = this.projectId
      this.data = data
      this.rows = rows
      this.files = files
      this.cursor = next
      if (page === '指定文件' && files.length === 1 && !files[0].withheld) {
        this.showPatch(files[0],this.selected.line || this.selected.start || 0,this.selected.side === 'left' || this.selected.side === 'old')
      }
    } catch (err) {
      if (generation === this.revision) this.error = (err as Error).message || '读取失败'
    } finally { if (generation === this.revision) this.busy = false }
  }

  async older(): Promise<void> {
    const cursor = this.data.nextCursor
    if (!cursor) return
    const generation = ++this.revision
    this.busy = true
    this.error = ''
    this.retry = () => { this.older() }
    try {
      const page = await studioRead(this.session,'issues.comments',reviewQuery(this.ref,cursor)) as ReviewResult
      if (generation !== this.revision) return
      this.rows = commentPage(this.rows,page.comments || [],true)
      this.data.nextCursor = page.nextCursor
    } catch (err) {
      if (generation === this.revision) this.error = (err as Error).message || '读取失败'
    } finally { if (generation === this.revision) this.busy = false }
  }

  visible(items: ReviewItem[]): ReviewItem[] {
    const query = this.filter.trim().toLowerCase()
    return items.filter((row: ReviewItem) => !query || itemText(row).toLowerCase().includes(query))
  }

  @Builder
  plainBody(value:string) {
    Text(value).fontColor(ink).width('100%').copyOption(CopyOptions.LocalDevice)
  }

  @Builder
  link(label:string, tap:()=>void) {
    Text(label).fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
      .onClick(tap)
  }

  @Builder
  note(value:string) {
    if (value) {
      Text(value).fontSize(14).fontColor(grey).width('100%').copyOption(CopyOptions.LocalDevice)
    }
  }

  @Builder
  comments(activity:boolean) {
    ForEach(activity ? (this.data.comments || []) : this.rows,(row:ReviewItem) => {
      Divider()
      this.note((row.author?.login || '匿名') + ' · ' + (row.createdAt || ''))
      this.renderBody(row.body || '')
    },(row:ReviewItem,index:number) => [row.id || index,row.createdAt,row.body].join(':'))
  }

  @Builder
  detail() {
    Text(this.data.title || '').fontSize(21).fontWeight(FontWeight.Bold).fontColor(ink).width('100%')
    if (this.ref.key) {
      this.note(this.ref.scope + ' · ' + this.ref.key + ' · ' + (this.data.state || '') + ' · ' + (this.data.author?.login || ''))
    } else {
      this.note(this.ref.repository + ' #' + this.ref.number + ' · ' + this.data.state + ' · ' + (this.data.author?.login || ''))
      this.note(this.data.headBranch + ' → ' + this.data.baseBranch + '   +' + this.data.additions + ' −' + this.data.deletions)
      this.link('更改文件 · ' + this.data.changedFiles,() => this.open('更改文件'))
      this.link('动态与讨论',() => this.open('动态'))
      this.link('审查导读',() => this.open('审查导读'))
      ForEach(this.data.checks || [],(check:ReviewItem) => { this.note(itemText(check)) })
    }
    if (this.data.url && markdownLink(this.data.url)) {
      this.link('打开原始页面',() => this.openSource(this.data.url || ''))
    }
    this.detailsMenu()
    ForEach([this.data.body || '暂无描述'],(body:string) => {
      this.renderBody(body)
    },(body:string) => body)
    Text('标签 · ' + (this.data.labels || []).map((i:ReviewItem) => itemText(i)).join('、'))
      .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
      .onClick(() => this.open('标签'))
    if (this.ref.key) {
      Text('负责人 · ' + (this.data.assignees || []).map((i:ReviewItem) => itemText(i)).join('、'))
        .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
        .onClick(() => this.open('负责人'))
      ForEach(this.data.linkedPullRequests || [],(row: ReviewItem) => {
        this.link(row.repository + ' #' + row.number + ' ' + row.title,() => this.openPR(row))
      })
      if (this.data.commentsUnavailable) { this.note('评论暂时无法读取') }
      if (this.data.nextCursor) { this.link('加载较早评论',() => { if (!this.busy) this.older() }) }
      this.comments(false)
    } else {
      Text('审阅者 · ' + (this.data.reviewers || []).map((i:ReviewItem) => itemText(i)).join('、'))
        .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
        .onClick(() => this.open('审阅者'))
    }
  }

  showFile(file:PatchFile):void {
    if (file.withheld) {
      const omitted:ReviewItem = {path:file.path}
      this.open('指定文件',omitted)
    } else {
      const row:ReviewItem = {path:file.path,diff:file.patch}
      this.open('文件',row)
    }
  }

  @Builder
  changes() {
    TextInput({placeholder:'查找文件',text:this.filter}).onChange((v:string) => { this.filter = v })
    if (this.ref.number) { this.verdictLinks() }
    if (this.data.truncated || this.data.incomplete) { this.note('部分差异未返回') }
    ForEach(this.files.filter((f:PatchFile) => f.path.toLowerCase().includes(this.filter.trim().toLowerCase())),
      (file:PatchFile) => {
        if (file.withheld && (!this.data.withheldFilesReadable || this.title === '指定文件')) {
          this.note(file.path + ' · 差异不可用')
        } else {
          this.link(file.path,() => this.showFile(file))
          if (this.title !== '更改文件' && this.title !== '指定文件' && !file.withheld) {
            Text(this.collapsed.includes(file.path) ? '展开差异' : '收起差异')
              .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
              .id('review-toggle:' + file.path)
              .onClick(() => {
                this.collapsed = toggleFilter(this.collapsed,file.path,true,this.files.length)
              })
            if (!this.collapsed.includes(file.path)) {
              this.note(file.patch.slice(0,1800))
            }
          }
        }
      },(file:PatchFile,index:number) => index.toString() + ':' + file.path + ':' + this.collapsed.includes(file.path) +
        ':' + file.withheld + ':' + this.data.withheldFilesReadable + ':' + this.title)
    if (this.title !== '指定文件' && this.data.nextCursor) { this.link('加载更多文件',() => { if (!this.busy) this.load(true) }) }
    if (!this.files.length) { this.note('没有可显示的更改') }
  }

  @Builder
  content() {
    if (this.title === '问题' || this.title === 'PR') {
      this.detail()
    } else if (this.title === '动态') {
      this.comments(true)
      ForEach(this.rows,(row:ReviewItem) => {
        this.link((row.path || '常规讨论') + (row.line ? ':' + row.line : '') + (row.isResolved ? ' · 已解决' : '') +
          (row.isOutdated ? ' · 已过期' : '') + '\n' + (row.comments?.[0]?.body || '').slice(0,150),() => this.open('讨论',row))
      })
      if (this.data.commentsTruncated || this.data.reviewThreadsTruncated) { this.note('讨论记录未完整返回') }
      ForEach(this.data.commits || [],(commit:ReviewItem) => { this.note(commit.messageHeadline || commit.title || '') })
      if (!this.rows.length && !this.data.comments?.length && !this.data.commits?.length) { this.note('暂无动态') }
    } else if (this.title === '讨论') {
      if (this.selected.path) {
        this.link(this.selected.path + (this.selected.line ? ':' + this.selected.line : ''),
          () => this.open('指定文件',this.selected))
      }
      this.comments(false)
      if (this.rights.reply && this.selected.id) { this.link('回复讨论',() => this.form('回复讨论')) }
      if (this.rights.resolve && this.selected.id && this.selected.canResolve !== false) {
        this.link(this.selected.isResolved ? '重新打开讨论' : '解决讨论',() => this.form('解决讨论'))
      }
      if (this.data.nextCursor) { this.link('继续阅读',() => { if (!this.busy) this.load(true) }) }
    } else if (this.title === '审查导读') {
      if (this.data.guide && this.data.guide?.headSha !== this.data.currentHeadSha) { this.note('导读版本与当前提交未能匹配') }
      this.link('刷新导读',() => this.load())
      if (this.rights.operate && this.data.run?._tag !== 'Running') {
        this.link('生成导读',() => this.form('生成导读'))
      }
      ForEach(this.rows,(stop:ReviewItem) => { this.link(stop.title || '',() => this.open('导读章节',stop)) })
      if (!this.rows.length) { this.note(this.data.run?.detail || (this.data.run?._tag === 'Running' ? '导读生成中' : '暂无导读')) }
    } else if (this.title === '导读章节') {
      Text(this.selected.title || '').fontSize(20).fontColor(ink)
      Text(this.selected.summary || '').fontColor(ink)
      ForEach(this.selected.files || [],(row:ReviewItem) => { this.link(itemText(row),() => {
        this.open('指定文件',row)
      }) })
      ForEach(this.selected.excerpts || [],(excerpt:ReviewItem) => {
        this.link(excerpt.path + ' · ' + excerpt.start + '–' + excerpt.end + ' ' + (excerpt.caption || ''),
          () => this.open('指定文件',excerpt))
      })
      ForEach(this.selected.notes || [],(note:ReviewItem) => {
        this.link(note.path + ':' + note.line + ' · ' + note.title + '\n' + (note.body || ''),() => this.open('指定文件',note))
      })
      this.link('下一章',() => this.nextStop())
      this.verdictLinks()
      ForEach(this.selected.questions || [],(question:string) => { this.note(question) })
    } else if (this.title === '提交更改') {
      this.commitView()
    } else if (this.title === '轮次更改' || this.title === '更改文件' || this.title === '指定文件' || this.title === '工作区更改' || this.title === '分支更改') {
      this.changes()
    } else if (this.title === 'Git') {
      this.note(this.cwd || '当前线程没有工作目录')
      if (this.cwd) {
        this.link('刷新 Git 状态',() => this.load())
      }
      if (this.status) {
        ForEach(repoSummary(this.status),(summary:string) => { this.note(summary) })
      }
      if (this.status?.isRepo) {
        ForEach(this.status?.workingTree.files || [],(file:StatusFile) => {
          this.note(file.path + ' · +' + file.insertions + ' −' + file.deletions)
        })
        this.gitActions()
        if (this.threadId) {
          Row({space:8}) {
            TextInput({text:this.turnQuery,placeholder:'指定会话轮次'}).type(InputType.Number).maxLength(8)
              .layoutWeight(1).onChange((v:string) => { this.turnQuery = v })
            Button('读取更改').enabled(Number(this.turnQuery) > 0).onClick(() => {
              this.turn = Number(this.turnQuery)
              this.open('轮次更改')
            })
          }.width('100%')
        }
        ForEach(this.reviewTurns,(turn:number) => {
          this.link('第 ' + turn + ' 轮更改',() => { this.turn = turn; this.open('轮次更改') })
        })
        this.link('分支',() => this.open('分支'))
        this.link('工作区更改',() => this.open('工作区更改'))
        this.link('分支更改',() => this.open('分支更改'))
      }
      this.link('关联 PR',() => this.open('关联 PR'))
    } else if (this.title === '关联 PR') {
      if (this.mayLink) { this.link('关联请求',() => this.form('关联请求')) }
      ForEach(this.rows,(row:ReviewItem) => {
        this.link(row.repository + ' #' + row.number + ' ' + (row.snapshot?.title || ''),() => this.openPR(row))
        if (this.mayWatch && row.snapshot?.state === 'open') {
          Text(this.watches.includes(this.linkKey(row)) ? '停止监视' : '监视变化')
            .fontSize(16).fontColor(accent).width('100%').padding({top:12,bottom:12})
            .onClick(() => {
            this.selected = row
            this.form('监视请求',(this.watches.includes(this.linkKey(row)) ? '停止监视 ' : '开始监视 ') + this.linkKey(row))
          })
        }
        if (this.mayLink) {
          this.link('取消关联',() => { this.selected = row; this.form('取消关联',this.linkKey(row)) })
        }
      },(row:ReviewItem) => this.linkKey(row) + ':' + this.watches.includes(this.linkKey(row)) +
        ':' + (row.snapshot?.title || '') + ':' + (row.snapshot?.state || ''))
      if (!this.rows.length) { this.note('当前线程没有关联 PR') }
    } else {
      TextInput({placeholder:'搜索' + this.title,text:this.filter}).onChange((v:string) => { this.filter = v })
        .onSubmit(() => this.load())
      if (this.title !== '标签') { this.link('查询 Studio',() => this.load()) }
      this.candidateView()
      if (this.cursor >= 0) { this.link('加载更多分支',() => { if (!this.busy) this.load(true) }) }
      if (this.data.truncated) { this.note('仅显示部分候选项') }
      if (!this.visible(this.rows).length) { this.note('没有匹配项') }
    }
  }

  nextStop():void {
    const stops = this.visits[this.visits.length-1].rows
    const index = stops.findIndex((stop:ReviewItem) => stop.title === this.selected.title)
    if (index >= 0 && stops[index+1]) {
      this.selected = stops[index+1]
      this.scroller.scrollTo({xOffset:0,yOffset:0})
    } else this.back()
  }

  showPatch(file:PatchFile,line:number = 0,left:boolean = false): void {
    this.first = -1
    this.last = -1
    this.title = '文件'
    this.selected = {path:file.path,diff:file.patch}
    this.lines = patchLines(file.patch)
    this.lineQuery = line ? (left ? '-' : '') + line : ''
    this.seekLine()
  }

  seekLine(): void {
    const value = this.lineQuery.trim()
    const oldSide = value.startsWith('-')
    const number = Math.abs(Number(value))
    this.target = value && number > 0 ? this.lines.findIndex((row:PatchLine) =>
      (oldSide ? row.oldLine : row.newLine) === number) : -1
    this.lineError = value && this.target < 0 ? '当前补丁没有这一行' : ''
    const generation = this.revision
    setTimeout(() => {
      if (generation === this.revision && this.title === '文件') {
        this.lineScroll.scrollToIndex(Math.max(this.target,0),false,ScrollAlign.CENTER)
      }
    },32)
  }

  neighbor(step:number): void {
    const index = this.files.findIndex((f:PatchFile) => f.patch === this.selected.diff && f.path === this.selected.path)
    const other = this.files[index+step]
    if (index >= 0 && other) this.showPatch(other)
  }

  @Builder
  patchView() {
    Row({space:8}) {
      Button('上一个').enabled(this.files.length > 1 && this.files[0]?.patch !== this.selected.diff)
        .onClick(() => this.neighbor(-1))
      Text(this.selected.path || '').fontColor(ink).layoutWeight(1).copyOption(CopyOptions.LocalDevice)
      Button('下一个').enabled(this.files.length > 1 && this.files[this.files.length-1]?.patch !== this.selected.diff)
        .onClick(() => this.neighbor(1))
    }.width('100%').padding(10)
    Row({space:8}) {
      TextInput({text:this.lineQuery,placeholder:'新行号，旧行号前加 −'}).layoutWeight(1)
        .onChange((v:string) => { this.lineQuery = v.replace('−','-') }).onSubmit(() => this.seekLine())
      Button('定位').onClick(() => this.seekLine())
    }.padding(8).width('100%')
    if (this.lineError) { this.note(this.lineError) }
    if (this.first >= 0) {
      Row({space:8}) {
        if (this.rights.inline && this.ref.number) {
          Button('行内评论').onClick(() => this.startInline(-1))
        } else if (this.threadId && !this.ref.number) {
          Button('评审评论').onClick(() => this.draftQuote())
        }
        Button('清除选区').onClick(() => { this.first = -1; this.last = -1 })
      }
    }
    if (this.verification) { this.note(this.verification) }
    List({scroller:this.lineScroll}) {
      ForEach(this.lines,(line:PatchLine,index:number) => {
        ListItem() {
          Row() {
            Text((line.oldLine || '') + ' ' + (line.newLine || '')).fontSize(11).fontColor(grey)
              .fontFamily('monospace').width(85).textAlign(TextAlign.End).padding({right:8})
              .id('review-line-' + line.oldLine + '-' + line.newLine)
              .constraintSize({minHeight:28}).onClick(() => this.selectLine(index))
            Text(line.text || ' ').fontFamily('monospace').fontSize(13).layoutWeight(1)
              .fontColor(line.text.startsWith('+') ? accent : line.text.startsWith('-') ?
                $r('app.color.ui_attention') : ink).copyOption(CopyOptions.LocalDevice)
              .onClick(() => this.selectLine(index))
          }.alignItems(VerticalAlign.Top).width('100%')
            .backgroundColor((this.first < 0 ? index === this.target :
              index >= Math.min(this.first,this.last) && index <= Math.max(this.first,this.last)) ? $r('app.color.ui_selected') : Color.Transparent)
        }
      },(line:PatchLine,index:number) => index.toString() + ':' + line.text)
    }.layoutWeight(1).width('100%')
      .parallelGesture(PanGesture({direction:PanDirection.Horizontal,distance:60})
        .onActionEnd((event:GestureEvent) => this.neighbor(event.offsetX > 0 ? -1 : 1)))
  }

  build() {
    Column() {
      Row() {
        Button('返回').onClick(() => this.back())
        Text(this.title).fontSize(18).fontColor(ink).textAlign(TextAlign.Center).layoutWeight(1)
        Text(this.rights.write ? '' : '只读').fontSize(14).fontColor(grey)
      }.width('100%').padding(12)
      if (this.title === '文件' && !this.dialog) {
        this.patchView()
      } else {
        Scroll(this.scroller) {
          Column({space:10}) {
            if (this.actionError) { this.note(this.actionError) }
            if (this.verification) { this.note(this.verification) }
            if (this.busy || this.applying) { LoadingProgress().width(28).height(28) }
            if (this.error) {
              this.note(this.error)
              if (this.error !== '无法识别项目引用') { this.link('重试',() => this.retry()) }
            }
            if (this.dialog) { this.formView() }
            else if (this.data.projectId || this.title === 'Git') { this.content() }
          }.width('100%').padding(16).alignItems(HorizontalAlign.Start).enabled(!this.applying)
        }.layoutWeight(1).align(Alignment.Top)
      }
    }.width('100%').height('100%').backgroundColor(paper)
  }
}
