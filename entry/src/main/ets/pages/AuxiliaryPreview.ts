import type { PhotoInfo } from '../Wire'

export function attachmentPreviewKind(info: PhotoInfo): string {
  if (!info.id || !Number.isSafeInteger(info.sizeBytes) || info.sizeBytes < 1) return ''
  const mime = info.mimeType.toLowerCase().split(';')[0].trim()
  if (['image/png','image/jpeg','image/webp','image/gif'].includes(mime)) {
    return info.sizeBytes <= 8 * 1024 * 1024 ? 'image' : ''
  }
  if (info.type==='file' && info.sizeBytes<=20*1024*1024) {
    if (mime==='application/pdf') return 'pdf'
    if (mime==='application/epub+zip') return 'epub'
    if (['audio/aac','audio/flac','audio/mpeg','audio/mp4','audio/wav','audio/x-wav','audio/ogg',
      'audio/opus','audio/webm','audio/aiff'].includes(mime) || voiceDuration(info)!==undefined) return 'audio'
  }
  if (info.sizeBytes > 512 * 1024) return ''
  if (mime.startsWith('text/') || ['application/json','application/xml','application/javascript'].includes(mime)) {
    return 'text'
  }
  if ((!mime || mime === 'application/octet-stream') && /\.(md|txt|ts|js|json|xml|csv|log|yaml|yml)$/i.test(info.name)) {
    return 'text'
  }
  return ''
}

export function attachmentImageSize(width: number, height: number): number {
  if (!Number.isSafeInteger(width) || !Number.isSafeInteger(height) || width <= 0 || height <= 0 ||
    width * height > 32000000) throw new Error('图片尺寸超出预览范围')
  return Math.min(1,2048 / Math.max(width,height))
}

export function voiceDuration(info:PhotoInfo): number | undefined {
  if (!Number.isSafeInteger(info.sizeBytes) || info.sizeBytes<=0) return undefined
  if (info.name.endsWith('.m4a') && (!info.mimeType || info.mimeType==='audio/mp4')) {
    const match=info.name.match(/^recording-\d{13}-([1-9]\d{0,8})ms\.m4a$/)
    return match ? Number(match[1])/1000 : undefined
  }
  if ((!info.mimeType || info.mimeType==='audio/wav') && /^(?:Voice(?: [1-9]\d*)?|recording-\d{13})\.wav$/.test(info.name)
    && info.sizeBytes>44 && info.sizeBytes%2===0) return (info.sizeBytes-44)/32000
  return undefined
}

export function mediaDuration(ms:number):string {
  const seconds=Number.isFinite(ms) ? Math.max(0,Math.floor(ms/1000)) : 0
  return Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0')
}

export function attachmentPages(info:PhotoInfo, gallery:PhotoInfo[]):PhotoInfo[] {
  if (attachmentPreviewKind(info)!=='image') return [info]
  const ids=new Set<string>()
  const rows:PhotoInfo[]=[]
  for (const row of gallery) {
    if (!row?.id || ids.has(row.id) || attachmentPreviewKind(row)!=='image') continue
    ids.add(row.id)
    rows.push(row.id===info.id?info:row)
  }
  return ids.has(info.id || '') ? rows : [info]
}

export function readRecording(bytes:Uint8Array, output:ArrayBuffer, length:number, offset?:number):number {
  if (offset===undefined || !Number.isSafeInteger(offset) || !Number.isSafeInteger(length) ||
    offset<0 || length<0 || !output) return -2
  if (offset>=bytes.length) return -1
  const count=Math.min(output.byteLength,length,bytes.length-offset)
  new Uint8Array(output).set(bytes.subarray(offset,offset+count))
  return count
}

// A draft has no server attachment ID. Only use the local bytes the picker already returned.
export function draftPreviewKind(info:PhotoInfo,length:number):string {
  if (length!==info.sizeBytes || length<1 || !Number.isSafeInteger(length)) return ''
  const mime=info.mimeType.toLowerCase().split(';')[0].trim()
  if (info.type==='file' && length<=20*1024*1024 && (!mime || mime==='application/octet-stream')) {
    if (/\.pdf$/i.test(info.name)) return 'pdf'
    if (/\.epub$/i.test(info.name)) return 'epub'
    if (length<=512*1024 && /\.html?$/i.test(info.name)) return 'html'
    if (/\.(mp3|wav|m4a|ogg|opus|aac|flac)$/i.test(info.name)) return 'audio'
    if (length<=8*1024*1024 && /\.(gif|png|webp|jpe?g)$/i.test(info.name)) return 'image'
  }
  const local:PhotoInfo={type:info.type,name:info.name,mimeType:mime,sizeBytes:length,id:'draft'}
  return attachmentPreviewKind(local)
}
