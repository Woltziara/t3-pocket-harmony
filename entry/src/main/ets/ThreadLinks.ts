export interface ThreadLocation { environment:string; id:string }

function validPart(s:string):boolean {
  return !!s.trim() && s===s.trim() && s.length<=512 && !/[\u0000-\u001f\u007f?#\\]/.test(s) && s!=='.' && s!=='..'
}

export function threadLocation(link:string):ThreadLocation|undefined {
  if (!link || link.length>2048 || /[\s?#]/.test(link)) return undefined
  let environment=''
  let id=''
  try {
    if (link.startsWith('t3-thread://v1/')) {
      id=link.slice('t3-thread://v1/'.length)
    } else if (link.startsWith('t3-thread://v2/')) {
      const pair=link.slice('t3-thread://v2/'.length)
      const slash=pair.indexOf('/')
      if (slash<1) return undefined
      environment=pair.slice(0,slash)
      id=pair.slice(slash+1)
    } else if (link.startsWith('https://app.t3.codes/threads/')) {
      const parts=link.slice('https://app.t3.codes/threads/'.length).split('/')
      if (parts.length!==2) return undefined
      environment=decodeURIComponent(parts[0])
      id=decodeURIComponent(parts[1])
      if (!environment || environment.includes('/')) return undefined
    } else return undefined
    if ((environment && !validPart(environment)) || !validPart(id) ||
      id.split('/').some((item:string) => !validPart(item))) return undefined
    return {environment:environment,id:id}
  } catch (e) { return undefined }
}

export function workflowLocation(uri:string):ThreadLocation|undefined {
  const prefix='https://app.t3.codes/workflows/'
  if (!uri.startsWith(prefix) || uri.length>2048) return undefined
  const link=threadLocation('https://app.t3.codes/threads/'+uri.slice(prefix.length))
  if (!link || link.id.includes('/')) return undefined
  return link
}

// Legacy Studio preference links share one screen per upstream Stack registration.
export function settingsLocation(url:string):string|undefined {
  if (url==='https://app.t3.codes/settings/project-grouping') return 'general'
  if (url==='https://app.t3.codes/settings/new-threads' ||
    url==='https://app.t3.codes/settings/agent-behavior') return 'threads/server'
  if (url==='https://app.t3.codes/settings/environment-new') return 'environments'
  return undefined
}

export interface RemoteDestination { environment:string; url:string }

// A hosted route pre-fills the repository and destination controls. The user supplies the clone action.
export function remoteDestination(link:string):RemoteDestination|undefined {
  const prefix='https://app.t3.codes/new/add-project/destination?'
  if (!link.startsWith(prefix) || link.length>2048 || /[\s#]/.test(link)) return undefined
  let environment=''
  let url=''
  try {
    for (const pair of link.slice(prefix.length).split('&')) {
      const divider=pair.indexOf('=')
      if (divider<1) return undefined
      const key=pair.slice(0,divider)
      const value=decodeURIComponent(pair.slice(divider+1))
      if (key==='environmentId' && !environment) environment=value
      else if (key==='remoteUrl' && !url) url=value
      else return undefined
    }
    if (!validPart(environment) || environment.includes('/') || !/^https:\/\/[A-Za-z0-9.-]+(?:\:[0-9]{1,5})?\/[a-z0-9_.~-]+\/[a-z0-9_.~/-]+$/i.test(url)) return undefined
    return {environment:environment,url:url}
  } catch (_) { return undefined }
}
