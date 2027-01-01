// Read the EPUB spine in memory. Never extract archive names to the file system.
export interface BookFile {
  path: string
  method: number
  offset: number
  size: number
  compressed: number
  crc: number
}
export interface BookSection {
  path:string
  title:string
}
export interface BookBlock {
  kind:string
  text:string
}
export type DecodeBookText = (value: Uint8Array) => string
export type InflateBookData = (source: ArrayBuffer, expected: number) => Promise<ArrayBuffer>

function validEntry(path:string): boolean {
  return !!path && path.length <= 2048 && !/[\\:\u0000-\u001f\u007f]/.test(path) &&
    path.split('/').every((part:string) => !!part && part !== '.' && part !== '..')
}

function invalidBook(): Error { return new Error('电子书目录损坏、受保护或超过预览限制') }

export function bookEntries(data:ArrayBuffer, decode: DecodeBookText): Map<string,BookFile> {
  if (data.byteLength < 22 || data.byteLength > 20*1024*1024) throw invalidBook()
  const view = new DataView(data)
  let end = data.byteLength-22
  const lower = Math.max(0,end-65535)
  while (end >= lower && (view.getUint32(end,true) !== 0x06054b50 ||
    end+22+view.getUint16(end+20,true) !== data.byteLength)) end--
  if (end < lower || view.getUint32(end+4,true) !== 0) throw invalidBook()
  const count = view.getUint16(end+10,true)
  let position = view.getUint32(end+16,true)
  const limit = position
  if (!count || count > 4096 || view.getUint16(end+8,true) !== count ||
    position + view.getUint32(end+12,true) !== end) throw invalidBook()
  const index = new Map<string,BookFile>()
  for (let i=0;i<count;i++) {
    if (position+46 > end || view.getUint32(position,true) !== 0x02014b50) throw invalidBook()
    const flags = view.getUint16(position+8,true)
    const method = view.getUint16(position+10,true)
    const compressed = view.getUint32(position+20,true)
    const size = view.getUint32(position+24,true)
    const length = view.getUint16(position+28,true)
    const local = view.getUint32(position+42,true)
    if (flags & 1 || local+30 > limit || view.getUint32(local,true) !== 0x04034b50 ||
      view.getUint16(local+6,true) !== flags || view.getUint16(local+8,true) !== method ||
      view.getUint16(local+26,true) !== length || length > 2048) throw invalidBook()
    const offset = local+30+length+view.getUint16(local+28,true)
    if (offset + compressed > limit || position+46+length > end) throw invalidBook()
    const path = decode(new Uint8Array(data,position+46,length))
    if (decode(new Uint8Array(data,local+30,length)) !== path) throw invalidBook()
    const crc = view.getUint32(position+16,true)
    position+=46+length+view.getUint16(position+30,true)+view.getUint16(position+32,true)
    if (!validEntry(path.endsWith('/') ? path.slice(0,-1) : path) || index.has(path)) throw invalidBook()
    if (!path.endsWith('/')) index.set(path,{path:path,method:method,offset:offset,size:size,compressed:compressed,crc:crc})
  }
  if (position !== end || !index.has('META-INF/container.xml')) throw invalidBook()
  return index
}

function bookCRC(bytes:Uint8Array): number {
  let crc = 0xffffffff
  for (let i=0;i<bytes.length;i++) {
    crc ^= bytes[i]
    for (let bit=0; bit<8; bit++) crc = (crc >>> 1) ^ ((crc & 1) ? 0xedb88320 : 0)
  }
  return (crc ^ 0xffffffff) >>> 0
}

export async function bookText(data:ArrayBuffer, entries:Map<string,BookFile>, path:string,
  inflate:InflateBookData, decode:DecodeBookText): Promise<string> {
  const entry = entries.get(path)
  if (!entry || !entry.size || entry.size > 2*1024*1024 || entry.compressed > 3*1024*1024 ||
    (entry.method !== 0 && entry.method !== 8) || entry.size > entry.compressed * 500) throw invalidBook()
  const packed = data.slice(entry.offset,entry.offset+entry.compressed)
  const body = entry.method === 0 ? packed : await inflate(packed,entry.size)
  const bytes = new Uint8Array(body)
  if (bytes.length !== entry.size || bookCRC(bytes) !== entry.crc) throw invalidBook()
  return decode(bytes)
}

function attribute(tag:string,key:string):string {
  const pattern=/\s+([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g
  let found=pattern.exec(tag)
  while (found) {
    if (found[1].toLowerCase() === key) return found[2] || found[3] || ''
    found=pattern.exec(tag)
  }
  return ''
}

export function bookPackage(container:string):string {
  const path=attribute(container.match(/<rootfile\b[^>]*>/i)?.[0] || '','full-path')
  if (!validEntry(path)) throw invalidBook()
  return path
}

export function bookSections(opfPath:string, xml:string, entries:Map<string,BookFile>): BookSection[] {
  const index = new Map<string,string>()
  const root = opfPath.slice(0,opfPath.lastIndexOf('/')+1)
  const items = xml.match(/<item\b[^>]*>/gi) ?? []
  for (const item of items) {
    const type=attribute(item,'media-type')
    if (type !== 'application/xhtml+xml' && type !== 'text/html') continue
    const uri=attribute(item,'href').split('#')[0]
    if (!uri || /^(?:[a-z][\w+.-]*:|[/\\])/i.test(uri)) continue
    const path=root+decodeURIComponent(uri)
    if (validEntry(path) && entries.has(path)) index.set(attribute(item,'id'),path)
  }
  const ordered:BookSection[]=[]
  const refs=xml.match(/<itemref\b[^>]*>/gi) ?? []
  for (const row of refs) {
    const path=index.get(attribute(row,'idref'))
    if (path) ordered.push({path:path,title:path.substring(path.lastIndexOf('/')+1)})
    if (ordered.length > 2048) throw invalidBook()
  }
  if (!ordered.length) throw invalidBook()
  return ordered
}

function plainEntities(value:string):string {
  return value.replace(/&(nbsp|amp|apos|quot|lt|gt|#\d{1,7}|#x[a-f0-9]{1,6});/gi,(raw:string,token:string) => {
    if (token[0] === '#') {
      const n=token[1].toLowerCase() === 'x' ? parseInt(token.slice(2),16) : Number(token.slice(1))
      return n < 32 || n > 0x10ffff || (n >= 0xd800 && n <= 0xdfff) ? ' ' : String.fromCodePoint(n)
    }
    const names:Record<string,string>={nbsp:' ',amp:'&',apos:"'",quot:'"',lt:'<',gt:'>'}
    return names[token.toLowerCase()] || raw
  })
}

// Only native Text receives output. Attributes, CSS, scripts and URLs never reach a WebView.
export function staticDocument(source:string):BookBlock[] {
  const blocks:BookBlock[]=[]
  let kind='body'
  let buffer=''
  let hidden=''
  let clipped=false
  const push=():void => {
    const value=plainEntities(kind==='pre' ? buffer : buffer.replace(/\s+/g,' ').trim())
    if (value) blocks.push({kind:kind,text:value})
    buffer=''
    kind='body'
  }
  const text = source.slice(0,524288)
  let cleaned=''
  let cursor=0
  while (cursor<text.length) {
    const start=text.indexOf('<!--',cursor)
    if (start<0) { cleaned+=text.slice(cursor); break }
    cleaned+=text.slice(cursor,start)
    const stop=text.indexOf('-->',start+4)
    if (stop<0) break
    cursor=stop+3
  }
  const tokens=cleaned.match(/<[^<>]*>|[^<]+|</g) ?? []
  for (const token of tokens) {
    if (blocks.length >= 600) { clipped=true; break }
    if (!token.startsWith('<')) {
      if (!hidden) buffer+=token
      continue
    }
    const tag=token.match(/^<(\/?)([a-z0-9:-]+)/i)
    if (!tag) continue
    const name=tag[2].toLowerCase()
    if (hidden) {
      if (tag[1] && name===hidden) hidden=''
      continue
    }
    if (/^(script|style|head|template|svg|canvas|iframe|object|noscript|form)$/.test(name)) {
      if (!tag[1] && !token.endsWith('/>')) hidden=name
      continue
    }
    if (name==='img') {
      const alt=attribute(token,'alt')
      if (alt) buffer+=' ['+alt+'] '
    } else if (name==='td' || name==='th') buffer+='   '
    else if (/^(h[1-6]|pre|p|li|br|div|section|tr|hr|blockquote|article)$/.test(name)) {
      push()
      if (tag[1]) continue
      if (name.startsWith('h') && name !== 'hr') kind='title'
      if (name==='li') buffer='• '
      if (name==='pre') kind='pre'
    }
  }
  push()
  if (clipped || source.length > 524288) blocks.push({kind:'notice',text:'本页预览已截断'})
  return blocks
}
