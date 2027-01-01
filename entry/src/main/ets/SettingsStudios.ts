import type { Session } from './Wire'

export interface StudioRecord {
  key: string
  environmentId: string
  origin: string
  pinned: boolean
  enabled: boolean
}

export interface StudioAccess {
  name: string
  icon: string
  canRename: boolean
  canChangeIcon: boolean
}
interface IdentityPolicy { lockedSettings: string[] }
interface IdentityCapabilities { environmentName?: boolean }
interface StudioSummary { environmentId: string; capabilities?: IdentityCapabilities }
interface IdentityFields { environmentName?: string; environmentIcon?: string | null }
interface IdentityConfig { environment: StudioSummary; managedPolicy?: IdentityPolicy; settings: IdentityFields }
interface IdentityUpdate { patch: IdentityFields }

export const studioIcons: string[] = ['','server','cloud','linux','desktop','laptop','mac-mini','mac-studio']
export const studioIconNames: string[] = ['自动识别','服务端','云环境','Linux','台式机','笔记本','Mac mini','Mac Studio']

export function studioKeys(raw: string): string[] {
  try {
    const items = JSON.parse(raw) as string[]
    if (!Array.isArray(items)) return []
    return items.filter((value: string,index: number) => typeof value === 'string' &&
      /^[a-f0-9-]{36}$/.test(value) && items.indexOf(value) === index)
  } catch (e) { return [] }
}

export function studioGroup(entry: StudioRecord): string {
  return entry.environmentId ? 'studio:' + entry.environmentId : 'entry:' + entry.key
}

export function studioGroups(items: StudioRecord[], active: string): StudioRecord[] {
  const ids = new Set<string>()
  const result: StudioRecord[] = []
  for (const row of items) {
    const id = studioGroup(row)
    if (ids.has(id)) continue
    ids.add(id)
    const routes = items.filter((p: StudioRecord) => studioGroup(p) === id)
    const first = routes.find((p: StudioRecord) => p.key === active) || routes.find((p: StudioRecord) => p.enabled) || row
    result.push(first)
  }
  return result.sort((a: StudioRecord,b: StudioRecord) => Number(b.pinned)-Number(a.pinned))
}

export function orderedStudios(items: StudioRecord[], key: string, delta: number): string[] {
  const result = items.map((entry: StudioRecord) => entry.key)
  const current = items.find((entry: StudioRecord) => entry.key === key)
  if (!current?.environmentId || Math.abs(delta) !== 1) return result
  const from = result.indexOf(key)
  for (let i = from + delta; i >= 0 && i < result.length; i += delta) {
    if (items[i].environmentId !== current.environmentId) continue
    result[from] = result[i]
    result[i] = key
    break
  }
  return result
}

export function localStudioChange(keys: string[], addresses: StudioRecord[], key: string, include: boolean): string[] {
  const entry = addresses.find((row: StudioRecord) => row.key === key)
  if (!entry) throw new Error('stale')
  const changed = addresses.filter((row: StudioRecord) => studioGroup(entry) === studioGroup(row)).map((row: StudioRecord) => row.key)
  const kept = keys.filter((id: string) => !changed.includes(id))
  return include ? kept.concat(changed) : kept
}

function canEditStudio(policy: IdentityPolicy | undefined, field: string): boolean {
  if (!policy) return true
  return Array.isArray(policy.lockedSettings) && !policy.lockedSettings.some((path: string) =>
    path === field || path.startsWith(field + '.') || field.startsWith(path + '.'))
}

export function studioAccess(config: Object, id: string, grants: string[]): StudioAccess {
  const payload = config as IdentityConfig
  if (!id || payload.environment?.environmentId !== id || !payload.settings) throw new Error('environment')
  const edit = grants.includes('settings:write') && grants.includes('orchestration:read')
  return {name:payload.settings.environmentName || '',icon:payload.settings.environmentIcon || '',
    canRename:edit && payload.environment.capabilities?.environmentName === true && canEditStudio(payload.managedPolicy,'environmentName'),
    canChangeIcon:edit && canEditStudio(payload.managedPolicy,'environmentIcon')}
}

export function studioUpdate(profile: StudioAccess, prior: StudioAccess, name: string, icon: string): IdentityUpdate {
  const patch: IdentityFields = {}
  if (name.trim() !== prior.name) {
    if (!profile.canRename || profile.name !== prior.name || name.trim().length > 64 || /[\u0000-\u001f]/.test(name)) {
      throw new Error('name')
    }
    patch.environmentName = name.trim()
  }
  if (icon !== prior.icon) {
    if (!profile.canChangeIcon || profile.icon !== prior.icon || !studioIcons.includes(icon)) throw new Error('icon')
    patch.environmentIcon = icon || null
  }
  if (!Object.keys(patch).length) throw new Error('empty')
  return {patch:patch}
}

export function routeAvailable(source: StudioRecord, route: Session, environmentId: string): boolean {
  return !!environmentId && environmentId === source.environmentId && route.environmentId === source.environmentId &&
    !!route.workspaceKey && route.workspaceKey === source.key && route.origin === source.origin
}
