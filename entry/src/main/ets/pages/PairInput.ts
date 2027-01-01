import { pairing } from '../Wire'
import { endpointOrigin } from '../SettingsAccess'

export interface PairFields {
  address:string
  code:string
}

// A code is valid only for the Studio the user inspected. Editing that address
// after scanning cannot silently redirect the previous code to another Studio.
export function pairOrigin(input:string):string {
  const value=input.trim()
  if (!value || /[\s#?\\@]/.test(value)) return ''
  const url=value.includes('://') ? value : 'https://'+value
  return endpointOrigin(url)
}

export function pairFields(raw:string):PairFields | undefined {
  try {
    const parsed=pairing(raw)
    if (!pairOrigin(parsed.origin) || /[\u0000-\u001f\u007f]/.test(parsed.code)) return undefined
    return {address:parsed.origin,code:parsed.code}
  } catch (_) { return undefined }
}

export function editPair(address:string,code:string,value:string,asCode:boolean):PairFields {
  const link=pairFields(value)
  if (link) return link
  if (asCode) return {address:address,code:value}
  const changed=!!pairOrigin(address) && pairOrigin(address)!==pairOrigin(value)
  return {address:value,code:changed?'':code}
}

export function directPair(address:string,code:string):string {
  const origin=pairOrigin(address)
  const token=code.trim()
  if (!origin || !token || /[\s\u0000-\u001f\u007f]/.test(token) || token.includes('://')) return ''
  try {
    const url=origin+'/pair#token='+encodeURIComponent(token)
    const parsed=pairing(url)
    return parsed.origin===origin && parsed.code===token ? url : ''
  } catch (_) { return '' }
}
