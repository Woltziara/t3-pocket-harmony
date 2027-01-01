export interface Rights {
  edit?:Rights | boolean
  changeRequest?: boolean
  editChangeRequest?: boolean
  labels?: boolean
  assignees?: boolean
  comment?: boolean
  request?: boolean
  listCandidates?:boolean
  searchCandidates?:boolean
  requestReviewers?: boolean
  inlineComment?: boolean
  rangeComment?: boolean
  reply?: boolean
  resolve?: boolean
  setState?: boolean
  actions?: string[]
  verdicts?: string[]
  mergeMethods?: string[]
  review?: Rights
  reviewers?: Rights
}


export interface ReviewRef {
  projectId: string
  host?: string
  tracker?: string
  scope?: string
  key?: string
  repository?: string
  number?: number
}
export interface ReviewQuery extends ReviewRef {
  cursor?: string
  threadId?: string
  query?: string
  path?: string
}
export interface ReviewItem {
  canResolve?:boolean
  isRemote?:boolean
  kind?:string
  url?:string
  watch?:Object
  loginId?:string
  tag?:string
  id?: string
  name?: string
  login?: string
  title?: string
  body?: string
  author?: ReviewItem
  createdAt?: string
  status?: string
  state?: string
  description?: string
  path?: string
  side?: string
  line?: number
  comments?: ReviewItem[]
  nextCommentsCursor?: string
  isResolved?: boolean
  isOutdated?: boolean
  isApplied?: boolean
  isRequested?: boolean
  current?: boolean
  upstreamRef?: string
  repository?: string
  host?: string
  number?: number
  snapshot?: ReviewItem
  note?: string
  questions?: string[]
  files?: ReviewItem[]
  excerpts?: ReviewItem[]
  notes?: ReviewItem[]
  caption?: string
  start?: number
  end?: number
  summary?: string
  messageHeadline?: string
  diff?: string
  truncated?: boolean
}
export interface ReviewResult extends ReviewRef {
  headSha?:string
  provider?:string
  viewer?:string
  writable?:boolean
  isDraft?:boolean
  expectedAccountId?:string
  capabilities?:Rights
  viewerPermissions?:Rights
  mergeCapabilities?:Record<string,boolean>
  states?:ReviewItem[]
  commentAudiences?:boolean
  diff?:string
  repositories?:ReviewItem[]
  threadId?:string
  toTurnCount?:number
  fromTurnCount?:number
  assigneeSearch?:boolean
  url?: string
  title?: string
  body?: string
  author?: ReviewItem
  state?: string
  labels?: ReviewItem[]
  assignees?: ReviewItem[]
  reviewers?: ReviewItem[]
  checks?: ReviewItem[]
  comments?: ReviewItem[]
  commentsCursor?: string
  commentsUnavailable?: boolean
  commentsTruncated?: boolean
  reviewThreadsTruncated?: boolean
  reviewThreads?: ReviewItem[]
  overviewThreads?: ReviewItem[]
  linkedPullRequests?: ReviewItem[]
  commits?: ReviewItem[]
  baseBranch?: string
  headBranch?: string
  additions?: number
  deletions?: number
  changedFiles?: number
  candidates?: ReviewItem[]
  truncated?: boolean
  patch?: string
  omittedFileStats?: ReviewItem[]
  withheldFilesReadable?: boolean
  nextCursor?: string
  guide?: Guide
  currentHeadSha?: string
  run?: GuideRun
  sources?: ReviewItem[]
  incomplete?: boolean
}
interface Guide { stops: ReviewItem[]; headSha: string }
interface GuideRun { _tag: string; detail?: string }
export interface BranchResult { refs: ReviewItem[]; nextCursor?: number; isRepo: boolean }
export interface BranchQuery { cwd: string; limit:number; refKind:string; cursor?: number; query?: string }
export interface PreviewQuery { cwd: string; sourceKind: string; ignoreWhitespace: boolean }
export interface PatchFile { path: string; patch: string; withheld?: boolean }

export function sourceRef(row: ReviewRef, projectId: string): ReviewRef {
  if (!projectId || row.projectId !== projectId) throw new Error('项目已切换，请返回列表')
  if (row.key && row.scope && row.tracker) {
    return { projectId, host:row.host, tracker:row.tracker, scope:row.scope, key:row.key }
  }
  if (!row.repository || !Number.isSafeInteger(row.number ?? 0) || (row.number ?? 0) < 1) {
    throw new Error('缺少 PR 标识')
  }
  return { projectId, host:row.host, repository:row.repository, number:row.number }
}

export function checkDetail(ref: ReviewRef, data: ReviewResult): void {
  if (data.projectId !== ref.projectId || !data.title) throw new Error('项目或详情不匹配')
  if (ref.key) {
    if (data.key !== ref.key || data.scope !== ref.scope || data.tracker !== ref.tracker ||
      (ref.host && data.host !== ref.host)) throw new Error('问题不匹配')
  } else if (ref.number !== data.number || ref.repository !== data.repository) {
    throw new Error('PR 不匹配')
  }
}

export function reviewQuery(ref: ReviewRef, cursor: string = '', threadId: string = '',
  query: string = '', path: string = ''): ReviewQuery {
  const input: ReviewQuery = sourceRef(ref,ref.projectId)
  if (cursor) input.cursor = cursor
  if (threadId) input.threadId = threadId
  if (query.trim()) input.query = query.trim().slice(0,100)
  if (path) input.path = path
  return input
}

export function commentPage(previous: ReviewItem[], page: ReviewItem[], older: boolean): ReviewItem[] {
  const seen = new Set<string>()
  const output: ReviewItem[] = []
  for (const row of older ? page.concat(previous) : previous.concat(page)) {
    if (row.id && seen.has(row.id)) continue
    if (row.id) seen.add(row.id)
    output.push(row)
  }
  return output
}

export function itemText(item: ReviewItem): string {
  return [item.name || item.login || item.path || item.title || '', item.status || '',
    item.description || item.note || '', item.upstreamRef || ''].filter((s: string) => s.length > 0).join(' · ')
}

// Preserve whitespace in Git paths and handle quoted C-style UTF-8 octets in patch headers.
function gitPath(raw: string): string {
  let path = raw
  if (path.startsWith('"') && path.endsWith('"')) {
    try {
      path = JSON.parse(path.replace(/\\[0-7]{3}(?:\\[0-7]{3})*/g, (run:string) => {
        const octets = run.slice(1).split('\\').map((s:string) => '%' + parseInt(s,8).toString(16).padStart(2,'0'))
        return JSON.stringify(decodeURIComponent(octets.join(''))).slice(1,-1)
      })) as string
    } catch { return raw }
  }
  return path.replace(/^[ab]\//,'')
}

export function patchFiles(patch: string): PatchFile[] {
  if (!patch) return []
  const files: PatchFile[] = []
  for (const block of patch.split(/(?=^diff --git )/m)) {
    const lines = block.split('\n')
    const hunk = lines.findIndex((s:string) => s.startsWith('@@'))
    const headers = hunk < 0 ? lines : lines.slice(0,hunk)
    const added = headers.find((s:string) => s.startsWith('+++ ') && s !== '+++ /dev/null')
    const removed = headers.find((s:string) => s.startsWith('--- '))
    const rename = headers.find((s:string) => s.startsWith('rename to '))
    const name = rename ? rename.slice(10) : (added || removed || '').slice(4) || lines[0].split(' b/').pop() || ''
    files.push({ path:gitPath(name) || '差异', patch:block })
  }
  return files
}

export interface FilterScope { projectId: string; host?: string; scope: string; tracker: string; query?: string }
interface PullFilters { author?: string; labels?: string[][] }
export interface SourceQuery {
  projectId?: string
  state: string
  limit: number
  query?: string
  cursors?: Record<string,string>
  labels?: string[]
  assignee?: string
  filters?: PullFilters
}

export function listRequest(pr:boolean,projectId:string,state:string,query:string,labels:string[],
  actor:string,cursors?:Record<string,string>): SourceQuery {
  const result:SourceQuery = {state,limit:pr ? 30 : 50}
  if (projectId) result.projectId = projectId
  if (query.trim()) result.query = query.trim().slice(0,200)
  if (cursors) result.cursors = cursors
  if (pr && (actor || labels.length)) {
    const filters:PullFilters = {}
    if (actor) filters.author = actor
    if (labels.length) filters.labels = labels.map((label:string) => [label])
    result.filters = filters
  } else if (!pr) {
    if (labels.length) result.labels = labels.slice()
    if (actor) result.assignee = actor
  }
  return result
}

export function mergeOptions(current:string[], rows:ReviewItem[], people:boolean):string[] {
  const seen = new Set<string>(current)
  for (const row of rows) {
    const value = people ? row.login : row.name
    if (value) seen.add(value)
  }
  return Array.from(seen)
}

export function toggleFilter(list:string[],value:string,multiple:boolean,limit:number):string[] {
  if (list.includes(value)) return list.filter((name:string) => name !== value)
  if (!multiple) return [value]
  return list.length < limit ? list.concat([value]) : list
}

export interface StatusFile { path:string; insertions:number; deletions:number }
interface TreeStatus {
  files: StatusFile[]; fileCount?: number; insertions: number; deletions: number; filesOmitted?: boolean
}
interface CurrentPR { repository?:string; url?:string; host?:string; number:number; title:string; state:string }
export interface RepoStatus {
  isRepo:boolean
  refName?:string
  headSha?:string
  isDefaultRef?:boolean
  hasUpstream:boolean
  hasWorkingTreeChanges:boolean
  aheadCount:number
  behindCount:number
  workingTree:TreeStatus
  pr?: CurrentPR
}

export function repoSummary(status:RepoStatus):string[] {
  if (!status.isRepo) return ['当前目录没有 Git 仓库']
  const tree = status.workingTree
  const lines = [(status.refName || '分离 HEAD') + (status.isDefaultRef ? ' · 默认分支' : '') +
    (status.headSha ? ' · ' + status.headSha.slice(0,8) : '')]
  lines.push(status.hasUpstream ? '领先 ' + status.aheadCount + ' · 落后 ' + status.behindCount : '未设置上游分支')
  lines.push(status.hasWorkingTreeChanges ? (tree.fileCount ?? tree.files.length) + ' 个文件 · +' +
    tree.insertions + ' −' + tree.deletions : '工作区干净')
  if (tree.filesOmitted) lines.push('未返回完整文件列表')
  if (status.pr) lines.push('#' + status.pr.number + ' ' + status.pr.title + ' · ' + status.pr.state)
  return lines
}

export interface PatchLine { oldLine:number; newLine:number; text:string }
export function patchLines(patch:string):PatchLine[] {
  let previous = 0
  let next = 0
  const output:PatchLine[] = []
  for (const line of patch.split('\n')) {
    let oldLine = 0
    let newLine = 0
    const header = /^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/.exec(line)
    if (header) {
      previous = Number(header[1])
      next = Number(header[2])
    } else if (previous || next) {
      if (line.startsWith('-') || line.startsWith(' ')) oldLine = previous++
      if (line.startsWith('+') || line.startsWith(' ')) newLine = next++
    }
    output.push({oldLine,newLine,text:line})
  }
  return output
}
