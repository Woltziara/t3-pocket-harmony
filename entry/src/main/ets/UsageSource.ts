export interface UsageLimitConfig {
  kind:string; url:string; label?:string; managementKey:string | Object; enabled:boolean
}
interface UsageConfigInput {
  environment:{environmentId:string}
  managedPolicy?:{lockedSettings:string[]}
  settings:{usageLimitSources?:Record<string,UsageLimitConfig>}
}
interface UsageSourceDelta { usageLimitSources:Record<string,UsageLimitConfig|null> }
export interface UsageSourceChange { patch:UsageSourceDelta }
export interface UsageSourceForm { enabled:boolean; label:string; writable:boolean; kind:string }

function usageConfig(data:Object,env:string,key:string):UsageLimitConfig {
  const config=data as UsageConfigInput
  if (!env || config.environment?.environmentId!==env || !key || key.length>160 ||
      ['__proto__','constructor','prototype'].includes(key) || /[\x00-\x1f]/.test(key)) throw new Error('连接已更换，请刷新')
  const sources = config.settings?.usageLimitSources
  const current = sources?.[key]
  if (!sources || !Object.keys(sources).includes(key) || !current ||
      !['cliproxy','http'].includes(current.kind) || !current.url?.trim()) throw new Error('当前环境没有这条来源配置')
  return current
}

export function sourceForm(input:Object,env:string,key:string,permissions:string[]):UsageSourceForm {
  const row=usageConfig(input,env,key)
  const policy=(input as UsageConfigInput).managedPolicy
  const field='usageLimitSources.'+key
  const allowed=!policy || (Array.isArray(policy.lockedSettings) &&
    !policy.lockedSettings.some((path:string)=>path===field || path.startsWith(field+'.') || field.startsWith(path+'.')))
  return {enabled:row.enabled!==false,label:row.label || '',kind:row.kind,
    writable:allowed && permissions.includes('settings:write') && permissions.includes('orchestration:read')}
}

export function usageSourceChange(input:Object,env:string,key:string,permissions:string[],prior:UsageSourceForm,
  name:string,enabled:boolean,remove:boolean):UsageSourceChange {
  const latest=sourceForm(input,env,key,permissions)
  if (!latest.writable || !prior.writable || prior.label!==latest.label ||
      prior.enabled!==latest.enabled || prior.kind!==latest.kind) throw new Error('来源或权限已变化，请重新读取')
  const source=usageConfig(input,env,key)
  const items: Record<string,UsageLimitConfig|null> = {}
  if (remove) items[key] = null
  else {
    if (name.trim().length>80 || /[\x00-\x1f]/.test(name)) throw new Error('名称过长或包含控制符')
    const next:UsageLimitConfig={kind:source.kind,url:source.url,label:name.trim() || undefined,
      managementKey:source.managementKey,enabled:enabled}
    items[key]=next
  }
  const patch:UsageSourceDelta={usageLimitSources:items}
  return {patch:patch}
}

export function removedSource(input:Object,env:string,key:string):boolean {
  const config=input as UsageConfigInput
  const list=config.settings?.usageLimitSources
  return !!env && env===config.environment?.environmentId && !!list && !Object.keys(list).includes(key)
}
