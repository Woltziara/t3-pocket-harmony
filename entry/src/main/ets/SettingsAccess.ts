// The creation form starts with a subset of the authenticated pairing permissions.
// The bearer, pair code and QR text are never stored as settings.
export const scopeLabels: Record<string,string> = {
  'orchestration:read':'查看会话',
  'orchestration:operate':'操作会话',
  'settings:write':'修改设置',
  'providers:manage':'管理提供商',
  'environment:maintain':'维护环境',
  'preview:operate':'操作预览',
  'diagnostics:read':'诊断与用量',
  'terminal:read':'查看终端',
  'terminal:operate':'操作终端',
  'source-control:write':'修改源码管理',
  'filesystem:read':'读取文件',
  'filesystem:write':'写入文件',
  'access:read':'查看授权',
  'access:write':'修改授权',
  'relay:read':'查看中继',
  'relay:write':'使用中继',
  'relay:configure':'配置中继',
}

interface PolicyLimits { clients?: string[]; linkedEnvironments?: boolean }
interface ManagedPolicy { limits?: PolicyLimits }
interface ConfigEnvironment { environmentId: string; capabilities?: PeerCapabilities }
interface PeerCapabilities { peerLinks?: boolean }
interface AccessProfile { environment: ConfigEnvironment; managedPolicy?: ManagedPolicy }
export interface PeerDraft { url: string; pairingCode: string; access: string; expectedEnvironmentId?: string }
export interface RoutingInput { host: string; repository: string; number: number; projectId: string; expectedAccountId?: string }
export interface LookupIdentity { host: string; repository: string }
export interface RoutingAccount { provider: string; accountId: string; host: string; viewer: string }
export interface RoutingMatch extends RoutingAccount { projectTitle: string; workspaceRoot: string }
export interface PullPreview { title: string; repository: string; number: number; state: string; projectId: string }
export const peerLevels: string[] = ['read-only','approval-required','auto-accept-edits','auto','full-access']
export interface SavedPeer { key: string; origin: string; environmentId: string }

export function selectPeer(input: SavedPeer, currentId: string, current: string): SavedPeer | undefined {
  const endpoint = endpointOrigin(input.origin)
  if (!currentId || !endpoint || !input.key || !input.environmentId ||
    input.environmentId === currentId || endpoint === endpointOrigin(current)) return undefined
  return {key:input.key,origin:endpoint,environmentId:input.environmentId}
}

export const peerLabels: string[] = ['只读','需要审批','自动接受编辑','自动','完全访问']
export const routingModes: string[] = ['off','read','read-write']
export const routingTitles: string[] = ['关闭','只读 PR','可读及操作']
export const readPairScopes: string[] = ['orchestration:read','filesystem:read','diagnostics:read','terminal:read']

export function connectionScopeError(data: Object, environmentId: string, scopes: string[], peer: boolean): string {
  if (!scopes.includes('access:write')) return '当前配对没有修改授权权限'
  const config = data as AccessProfile
  if (!environmentId || environmentId !== config.environment?.environmentId) return '当前环境已变更'
  const limits = config.managedPolicy?.limits
  if (peer) {
    if (limits?.linkedEnvironments === false) return '组织策略禁止关联环境'
    if (config.environment.capabilities?.peerLinks === false) return '当前 Studio 不支持关联'
  } else if (limits?.clients !== undefined &&
    (!Array.isArray(limits.clients) || !limits.clients.includes('remote'))) return '组织策略禁止远程设备配对'
  return ''
}

export function pairingChoices(scopes: string[]): string[] {
  return Object.keys(scopeLabels).filter((key: string) => scopes.includes(key))
}

export function validateDelegation(grants: string[], selected: string[]): boolean {
  const allowed = pairingChoices(grants)
  return grants.includes('access:write') && !!selected.length &&
    selected.every((scope: string,i: number) => allowed.includes(scope) && selected.indexOf(scope) === i)
}

export function endpointOrigin(value: string): string {
  const clean = value.trim().toLowerCase().replace(/\/+$/,'')
  if (!/^https:\/\/[a-z0-9.-]+(:[0-9]{1,5})?$/.test(clean)) return ''
  const address = clean.slice(8).split(':')
  if (address.length > 1 && (Number(address[1]) < 1 || Number(address[1]) > 65535)) return ''
  if (address[0].split('.').some((part: string) => !part || part.length > 63 || part.startsWith('-') || part.endsWith('-'))) return ''
  return 'https://' + address[0] + (address[1] && Number(address[1]) !== 443 ? ':' + Number(address[1]) : '')
}

export function peerDraft(current: string, address: string, code: string, level: string): PeerDraft {
  const target = endpointOrigin(address)
  if (!target || target === endpointOrigin(current) || !peerLevels.includes(level)) throw new Error('invalid-peer')
  const normalized = code.trim()
  if (!normalized || normalized.length > 512 || /[\s\u0000-\u001f]/.test(normalized) || normalized.includes('://')) {
    throw new Error('invalid-pairing')
  }
  return {url:target,pairingCode:normalized,access:level}
}

export function routingEndpointKey(environmentId: string, origin: string): string {
  const clean = endpointOrigin(origin)
  if (!environmentId || !clean) return ''
  return JSON.stringify(['RemoteConnectionTarget',environmentId,clean,'wss://' + clean.slice(8)])
}

export function effectiveRouting(key: string, stored: string): string {
  if (!key || !stored) return 'off'
  try {
    const fields = JSON.parse(stored) as string[]
    if (Array.isArray(fields) && fields[0] === key && routingModes.includes(fields[1])) return fields[1]
  } catch (e) {}
  return 'off'
}

export function parsePullLink(value: string, projectId: string): RoutingInput {
  const match = /^https:\/\/([a-z0-9.-]+)\/([a-zA-Z0-9_.-]+\/[a-zA-Z0-9_.-]+)\/pull\/([1-9][0-9]*)\/?$/.exec(value.trim())
  if (!match || !projectId || !endpointOrigin('https://' + match[1]) || !Number.isSafeInteger(Number(match[3])) ||
    match[2].split('/').some((name: string) => name === '.' || name === '..')) throw new Error('invalid-url')
  return {host:match[1],repository:match[2],number:Number(match[3]),projectId:projectId}
}

export function routedPreview(input: RoutingInput, source: RoutingAccount, target: RoutingMatch): boolean {
  return !!source?.viewer && !!source.accountId && source.host === input.host && source.host === target?.host &&
    source.accountId === target.accountId && source.provider === target.provider && source.viewer === target.viewer
}
