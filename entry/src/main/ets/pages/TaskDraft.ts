import type { Model, Command } from '../Wire'

export interface TaskRef {
  name: string
  current: boolean
  isRemote?: boolean
  remoteName?: string
  upstreamRef?: string
  worktreePath?: string | null
}
export interface TaskRefs {
  refs: TaskRef[]
  nextCursor: number | null
  isAtRepositoryRoot?: boolean
  isRepo: boolean
}
export interface TaskFolder {
  path: string
  name: string
  state: string
  hasCommits?: boolean
}
export interface TaskPath { path: string }
export interface TaskWorkspace {
  type: string
  branch?: string
  baseRef?: string
  startFromOrigin?: boolean
  repositories?: TaskPath[]
  worktreePath?: string
}
export interface TaskLaunch {
  commandId: string
  creationSource: string
  threadId: string
  projectId: string
  title: string
  modelSelection: Model
  runtimeMode: string
  interactionMode: string
  workspaceStrategy: TaskWorkspace
}

export class TaskDraft {
  mode: string = ''
  interaction: string = ''
  model?: Model
  branch: string = ''
  worktreePath: string = ''
  worktree: boolean = false
  fromOrigin: boolean = false
  repositories?: string[]
  repositoryCount: number = -1
}

export function taskLaunch(command: Command, draft: TaskDraft): TaskLaunch {
  if (!command.modelSelection || !command.projectId || !command.title) throw new Error('请先选择项目和模型')
  const workspace: TaskWorkspace = {type:'root'}
  if (draft.worktree) {
    if (!draft.branch) throw new Error('请选择工作树基准分支')
    if (draft.repositoryCount < 0) throw new Error('请先读取仓库列表')
    if (draft.repositoryCount > 8 && draft.repositories === undefined) throw new Error('请明确选择仓库或清空')
    workspace.type = 'worktree'
    workspace.baseRef = draft.branch
    if (draft.fromOrigin) workspace.startFromOrigin = true
    if (draft.repositories !== undefined) workspace.repositories = draft.repositories.map((path:string): TaskPath => ({path:path}))
  } else {
    if (draft.branch) workspace.branch = draft.branch
    if (draft.worktreePath) {
      workspace.type = 'existing_worktree'
      workspace.worktreePath = draft.worktreePath
    }
  }
  return {commandId:command.commandId,creationSource:command.creationSource,threadId:command.threadId,
    projectId:command.projectId,title:command.title,modelSelection:draft.model ?? command.modelSelection,
    runtimeMode:draft.mode || 'approval-required', interactionMode:draft.interaction || 'default',workspaceStrategy:workspace}
}

export function needsCheckout(ref: TaskRef, worktree: boolean): boolean {
  return !worktree && !ref.current && !ref.worktreePath
}

export function checkoutTarget(ref: TaskRef, root: boolean | undefined, worktree: boolean): string {
  if (worktree || ref.current || !ref.worktreePath) return ''
  if (root !== true) throw new Error('只有明确位于仓库根目录的项目才可复用工作树')
  return ref.worktreePath
}

export function taskRepositories(rows: TaskFolder[]): TaskFolder[] {
  return rows.filter((row:TaskFolder) => row.state === 'git' && row.hasCommits !== false)
}

export function selectedPaths(rows: TaskFolder[], chosen?: string[]): string[] {
  if (chosen === undefined && rows.length > 8) return []
  return rows.filter((row:TaskFolder) => !chosen || chosen.includes(row.path)).map((row:TaskFolder) => row.path)
}

export function newTaskPath(root: string, title: string): string {
  const name = title.trim()
  if (!root || !name || name.length > 200) return ''
  let slug = name.toLowerCase().replace(/ß/g,'ss').replace(/ł/g,'l').replace(/ø/g,'o')
    .replace(/æ/g,'ae').replace(/œ/g,'oe').replace(/[đð]/g,'d').replace(/þ/g,'th')
    .replace(/ħ/g,'h').replace(/ı/g,'i').replace(/ĸ/g,'q').replace(/ŋ/g,'n').replace(/ŧ/g,'t')
    .replace(/ŀ/g,'l').replace(/ŉ/g,'n').normalize('NFKD').replace(/[\u0300-\u036f]/g,'')
    .replace(/['‘’]/g,'').replace(/[^a-z0-9]+/g,'-').replace(/^-+/,'').slice(0,64).replace(/-+$/,'') || 'project'
  if (/^(con|prn|aux|nul|com[1-9]|lpt[1-9])$/.test(slug)) slug += '-project'
  return root.replace(/[\\/]+$/,'') + (root.includes('\\') ? '\\' : '/') + slug
}

export function repositoryLeaf(url: string): string {
  if (!/^(https:\/\/[a-z0-9.-]+(:[0-9]+)?\/|git@[a-z0-9.-]+:|ssh:\/\/git@[a-z0-9.-]+(:[0-9]+)?\/)[a-z0-9_./~-]+$/i.test(url)) return ''
  const parts = url.split('/')
  if (parts.includes('..') || parts.includes('.')) return ''
  const name = parts[parts.length-1].replace(/\.git$/i,'')
  return /^[A-Za-z0-9_-][A-Za-z0-9_.-]*$/.test(name) ? name : ''
}

export interface TaskClone {
  projectId:string
  title:string
  createdAt:string
  remoteUrl:string
  destinationPath:string
}
export function taskClone(id: string, url: string, path: string, date: string): TaskClone {
  const name = repositoryLeaf(url)
  if (!name || !path.trim()) throw new Error('请检查仓库地址和目标目录')
  return {projectId:id,title:name,createdAt:date,remoteUrl:url,destinationPath:path.replace(/\/+$/,'')+'/'+name}
}

export function canAddProject(scopes:string[], remote:boolean): boolean {
  return scopes.includes('orchestration:operate') && (!remote || scopes.includes('source-control:write'))
}

export interface TaskConfig { newProjectsRoot?:string }
export interface TaskName { name:string }
export interface TaskLookup { provider:string; repository:string }
export interface TaskRemote { url:string }
export interface TaskCreated { projectId:string; workspaceRoot?:string; cwd?:string; commitError?:string }
export interface TaskEmpty {}


export interface TaskProgress {
  projectId:string
  phase:string
  percent?:number | null
}

export function cloneProgress(rows:TaskProgress[], id:string): string {
  if (!id) return ''
  const row=rows.find((item:TaskProgress) => item.projectId === id)
  if (!row) return '等待 Studio 返回克隆状态'
  if (row.phase === 'done') return ''
  if (row.phase === 'failed') return '克隆失败，请在 Studio 检查仓库地址、目录和权限'
  if (row.phase === 'cancelled') return '克隆已取消'
  return '正在克隆' + (typeof row.percent === 'number' ? ' · '+row.percent+'%' : '…')
}
