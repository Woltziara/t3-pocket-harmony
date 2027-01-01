import { ReviewItem, ReviewRef, ReviewResult, PatchLine, RepoStatus, StatusFile, Rights } from './ReviewData'

export interface Access {
  write:boolean
  operate:boolean
  edit:boolean
  labels:boolean
  assignees:boolean
  request:boolean
  comment:boolean
  reply:boolean
  resolve:boolean
  inline:boolean
  state:boolean
  merge:string[]
  verdicts:string[]
}

export function access(scopes:string[], data:ReviewResult):Access {
  const write = scopes.includes('source-control:write')
  const operate = scopes.includes('orchestration:operate')
  const cap = data.capabilities
  const user = data.viewerPermissions
  const enabled = write && (!data.key || data.writable === true)
  const open = enabled && data.state === 'open' && !!data.number && !!data.repository
  const merge = open && data.headSha && cap?.actions?.includes('merge') && !data.isDraft &&
    user?.actions?.includes('merge') ? (cap.mergeMethods || []).filter((method:string) =>
      ['merge','squash','rebase'].includes(method) && data.mergeCapabilities?.[method] === true) : []
  const verdicts = open ? (cap?.review?.verdicts || []).filter((v:string) =>
    ['approve','comment','request-changes'].includes(v) && user?.verdicts?.includes(v) === true) : []
  const own = !!data.viewer && data.viewer.toLowerCase() === data.author?.login?.toLowerCase()
  const canEdit = user?.editChangeRequest ?? (own || user?.actions?.includes('merge') === true)
  return {
    write,operate,
    edit:enabled && (data.key ? cap?.edit === true && user?.edit === true :
      (cap?.edit as Rights | undefined)?.changeRequest === true && canEdit),
    labels:enabled && cap?.labels === true && (data.key ? user?.labels === true : !!user && user.labels !== false),
    assignees:enabled && cap?.assignees === true && user?.assignees === true,
    request:open && cap?.reviewers?.request === true && user?.requestReviewers === true,
    comment:enabled && cap?.comment === true && user?.comment === true,
    reply:enabled && cap?.review?.reply === true && user?.comment === true,
    resolve:enabled && cap?.review?.resolve === true && user?.resolve === true,
    inline:verdicts.length > 0 && cap?.review?.inlineComment === true && user?.comment === true,
    state:enabled && user?.setState === true,
    merge,
    verdicts
  }
}

export interface Position { kind:string; oldLine?:number; newLine?:number; side?:string }
export interface InlineDraft { path:string; position:Position; startPosition?:Position; body:string }
export interface Person { id:string; kind:string }
export interface ReviewInput extends ReviewRef {
  title?:string
  body?:string
  audience?:string
  cursor?:string
  query?:string
  refresh?:boolean
  labels?:string[]
  assignees?:string[]
  reviewers?:Person[]
  requested?:boolean
  applied?:boolean
  threadId?:string
  resolved?:boolean
  expectedHeadSha?:string
  action?:string
  mergeMethod?:string
  verdict?:string
  comments?:InlineDraft[]
  state?:string
}

export function position(line:PatchLine):Position {
  if (line.newLine && line.oldLine) return {kind:'context',oldLine:line.oldLine,newLine:line.newLine,side:'right'}
  if (line.newLine) return {kind:'added',newLine:line.newLine}
  if (line.oldLine) return {kind:'deleted',oldLine:line.oldLine}
  throw new Error('请选择代码行')
}

export function reviewInput(ref:ReviewRef, rights:Access, verdict:string, body:string,
  drafts:InlineDraft[], head:string, latest:string, provider:string):ReviewInput {
  if (!rights.verdicts.includes(verdict) || (drafts.length && !rights.inline)) throw new Error('当前无权提交此评审')
  if (!head || head !== latest) throw new Error('提交已变化，请重新检查差异')
  if (!body.trim() && verdict !== 'approve' && (!drafts.length || (provider === 'forgejo' && verdict === 'request-changes'))) {
    throw new Error('请填写评审意见')
  }
  return {projectId:ref.projectId,repository:ref.repository,number:ref.number,host:ref.host,
    verdict,body,expectedHeadSha:head,comments:drafts.slice()}
}

export function choiceKey(row:ReviewItem,page:string):string {
  if (page === '审阅者') return (row.kind || '') + ':' + (row.id || '')
  return page === '负责人' ? row.login || '' : row.name || ''
}

export function applied(row:ReviewItem):boolean {
  return !!(row.isApplied || row.isRequested)
}

// Apply removals before additions. A failed second batch must not replay the first.
export interface Change { method:string; input:ReviewInput }
export function changes(ref:ReviewRef,page:string,rights:Access,candidates:ReviewItem[],selection:string[]):Change[] {
  const labels = page === '标签'
  if (!(labels ? rights.labels : ref.key ? rights.assignees : rights.request)) throw new Error('无权修改选择')
  const result:Change[] = []
  if (ref.key) {
    if (selection.length > (labels ? 50 : 25)) throw new Error('超出选择上限')
    const input:ReviewInput = {projectId:ref.projectId,tracker:ref.tracker,host:ref.host,scope:ref.scope,key:ref.key}
    if (labels) input.labels = selection.slice()
    else input.assignees = selection.map((login:string) => {
      const candidate = candidates.find((row:ReviewItem) => row.login === login)
      if (!candidate?.id) return login
      return candidate.id
    })
    return [{method:'issues.update',input}]
  }
  for (const add of [false,true]) {
    const batch = candidates.filter((row:ReviewItem) =>
      applied(row) !== add && selection.includes(choiceKey(row,page)) === add)
    for (let i = 0; i < batch.length; i += 25) {
      const input:ReviewInput = {projectId:ref.projectId,repository:ref.repository,host:ref.host,number:ref.number}
      const slice = batch.slice(i,i+25)
      if (labels) {
        input.labels = slice.map((row:ReviewItem) => row.name || '')
        input.applied = add
      } else {
        input.reviewers = slice.map((row:ReviewItem):Person => {
          if (!row.id || !row.kind) throw new Error('审阅者标识缺失')
          return {id:row.id,kind:row.kind}
        })
        input.requested = add
      }
      result.push({method:labels ? 'pullRequests.setLabels' : 'pullRequests.requestReviewers',input})
    }
  }
  return result
}

export interface CommitInput {
  actionId:string
  cwd:string
  action:string
  featureBranch:boolean
  expectedBranch:string
  commitMessage?:string
  filePaths?:string[]
}
export function commitInput(status:RepoStatus,branch:string,cwd:string,action:string,id:string,
  message:string,paths:string[],feature:boolean,rights:Access):CommitInput {
  if (!['commit','commit_push','commit_push_pr','push','create_pr'].includes(action)) throw new Error('未知 Git 操作')
  if (!rights.write || !branch || status.refName !== branch || !cwd || !status.isRepo ||
    (feature && !rights.operate)) throw new Error('请刷新分支和权限后重试')
  const input:CommitInput = {cwd,actionId:id,action,expectedBranch:branch,featureBranch:feature}
  if (action.startsWith('commit')) {
    const files = status.workingTree.files
    if (status.workingTree.filesOmitted || !paths.length ||
      paths.some((p:string) => !files.some((f:StatusFile) => f.path === p))) throw new Error('请检查选中的文件')
    input.filePaths = paths.slice()
    if (message.trim()) input.commitMessage = message.trim()
  }
  return input
}

export function selectionText(path:string,lines:PatchLine[],first:number,last:number):string {
  if (!lines[first] || !lines[last]) throw new Error('请选择评审行')
  return path + '\n' + lines.slice(Math.min(first,last),Math.max(first,last)+1)
    .map((row:PatchLine) => '> ' + (row.newLine || row.oldLine) + ' ' + row.text).join('\n')
}

export class ReviewMethods {
  static readonly issues_comment = 'issues.comment'
  static readonly issues_setState = 'issues.setState'
  static readonly issues_update = 'issues.update'
  static readonly pullRequests_comment = 'pullRequests.comment'
  static readonly pullRequests_generateReviewGuide = 'pullRequests.generateReviewGuide'
  static readonly pullRequests_replyToThread = 'pullRequests.replyToThread'
  static readonly pullRequests_runAction = 'pullRequests.runAction'
  static readonly pullRequests_setThreadResolution = 'pullRequests.setThreadResolution'
  static readonly pullRequests_submitReview = 'pullRequests.submitReview'
  static readonly pullRequests_update = 'pullRequests.update'
  static readonly vcs_createRef = 'vcs.createRef'
  static readonly vcs_switchRef = 'vcs.switchRef'
}
