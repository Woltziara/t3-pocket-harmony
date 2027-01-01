export interface MarkdownBlock {
  kind: string
  text: string
  level: number
  start: number
  language?: string
  cells?: string[]
  columnWeights?: number[]
}
export interface MarkdownSpan { kind: string; text: string; url?: string }

// apps/mobile/src/features/files/filePath.ts
export function isMarkdownPreviewFile(path: string): boolean {
  return /\.(?:md|mdx|markdown|mdown|mkd)$/i.test(path)
}

export function markdownLink(url: string): boolean {
  const match = /^https:\/\/([a-zA-Z0-9.-]+)(?::(\d{1,5}))?(?:[/?#][^\s\\\u0000-\u001f\u007f]*)?$/i.exec(url)
  return !!match && !match[1].includes('..') && !match[1].startsWith('.') &&
    (!match[2] || (Number(match[2]) > 0 && Number(match[2]) <= 65535))
}

export function studioThreadId(url: string, environmentId: string): string {
  const match = /^t3-thread:\/\/v2\/([a-zA-Z0-9-]+)\/([a-zA-Z0-9._:%-]+)$/.exec(url)
  if (!match || match[1] !== environmentId) return ''
  try {
    const id = decodeURIComponent(match[2])
    return /^[a-zA-Z0-9._:%-]+$/.test(id) ? id : ''
  } catch {
    return ''
  }
}

export function markdownInline(text: string): MarkdownSpan[] {
  const spans: MarkdownSpan[] = []
  const syntax = /\\([\\`*_[\]~!])|(`+)(.*?)\2|(!?)\[([^\]\n]*)\]\((<[^<>\n]+>|\/Users\/[^()\n]+|(?:[^\s()<>]|\([^()\n]*\))+?)(?:[ \t]+(?:"[^"\n]*"|'[^'\n]*'))?\)|(\*\*|(?<![a-zA-Z0-9_])__|~~|\*|(?<![a-zA-Z0-9_])_)(\S(?:.*?\S)?)\7/g
  let offset = 0
  for (let match = syntax.exec(text); match; match = syntax.exec(text)) {
    if (offset < match.index) spans.push({kind:'text',text:text.slice(offset,match.index)})
    if (match[1]) spans.push({kind:'text',text:match[1]})
    else if (match[2]) spans.push({kind:'code',text:match[3]})
    else if (match[6]) {
      const url = match[6].startsWith('<') ? match[6].slice(1,-1) : match[6]
      const label = match[5] || url.split('/').pop() || '媒体'
      const media = mediaKind(url)
      const web = markdownLink(url)
      const relative = !/^(?:[a-zA-Z][\w+.-]*:(?!\d+(?::\d+|[-–]\d+)?(?:[#?]|$))|\/\/|\\)/.test(url) && !/[\u0000-\u001f\u007f]/.test(url)
      if ((web || relative) && (match[4] || media)) {
        spans.push({kind:match[4] ? 'embed' : 'media',text:label,url:url})
      } else if (web) spans.push({kind:'link',text:label,url:url})
      else if (relative) spans.push({kind:url.startsWith('/') ? 'path' : 'relative',text:label,url:url})
      else if (/^t3-thread:\/\/v2\/[a-zA-Z0-9-]+\/[a-zA-Z0-9._:%-]+$/.test(url)) {
        spans.push({kind:'thread',text:label,url:url})
      } else spans.push({kind:'text',text:match[0]})
    } else {
      const marker = match[7]
      const kind = marker === '~~' ? 'strike' : marker.length === 2 ? 'strong' : 'emphasis'
      spans.push({kind:kind,text:match[8]})
    }
    offset = syntax.lastIndex
  }
  if (offset < text.length) spans.push({kind:'text',text:text.slice(offset)})
  return spans
}

function tableCells(line: string): string[] {
  const trimmed = line.trim().replace(/^\|/, '').replace(/(^|[^\\])\|$/, '$1')
  return trimmed.split(/(?<!\\)\|/).map((cell: string) => cell.trim().replace(/\\\|/g,'|'))
}

export function markdownBlocks(source: string): MarkdownBlock[] {
  const blocks: MarkdownBlock[] = []
  const lines = source.replace(/\r\n/g, '\n').split('\n')
  for (let row = 0; row < lines.length; row++) {
    const line = lines[row]
    const start = row
    const marker = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/)
    if (marker) {
      const code: string[] = []
      const delimiter = marker[1]
      const language = marker[2].trim().split(/\s/)[0]
      while (++row < lines.length) {
        const closing = lines[row].match(/^ {0,3}(`{3,}|~{3,})\s*$/)
        if (closing && closing[1][0] === delimiter[0] && closing[1].length >= delimiter.length) break
        code.push(lines[row])
      }
      blocks.push({kind:'code',text:code.join('\n'),level:0,start:start,language:language})
      continue
    }
    if (line.includes('|') && row + 1 < lines.length) {
      const headers = tableCells(line)
      const separator = tableCells(lines[row+1])
      if (separator.length === headers.length && separator.every((cell: string) => /^:?-{3,}:?$/.test(cell))) {
        const first = blocks.length
        blocks.push({kind:'table',text:line,level:1,start:start,cells:headers})
        row++
        while (row + 1 < lines.length && lines[row+1].includes('|')) {
          const body = tableCells(lines[row+1])
          if (body.length !== headers.length) break
          row++
          blocks.push({kind:'table',text:lines[row],level:0,start:row,cells:body})
        }
        const weights = headers.map((cell: string) => Math.min(24,Math.max(8,cell.length)))
        for (let index = first + 1; index < blocks.length; index++) {
          const cells = blocks[index].cells ?? []
          cells.forEach((cell: string, column: number) => {
            weights[column] = Math.min(24,Math.max(weights[column],cell.length))
          })
        }
        for (let index = first; index < blocks.length; index++) blocks[index].columnWeights = weights
        continue
      }
    }
    if (!line.trim()) continue
    const heading = line.match(/^ {0,3}(#{1,6})\s+(.*)$/)
    const quote = line.match(/^ {0,3}> ?(.*)$/)
    const rule = /^ {0,3}([-*_])(?:\s*\1){2,}\s*$/.test(line)
    const list = line.match(/^(\s*)([-+*]|\d+[.)])\s+(.*)$/)
    if (heading) blocks.push({kind:'heading',text:heading[2],level:heading[1].length,start:start})
    else if (quote) blocks.push({kind:'quote',text:quote[1],level:0,start:start})
    else if (rule) blocks.push({kind:'rule',text:'',level:0,start:start})
    else if (list) {
      const label = /^\[([ xX])\]\s+/.test(list[3])
        ? list[3].replace(/^\[ \]\s+/, '☐  ').replace(/^\[[xX]\]\s+/, '☑  ')
        : (list[2].length === 1 ? '•' : list[2]) + '  ' + list[3]
      blocks.push({kind:'list',text:label,level:Math.min(4,Math.floor(list[1].length / 2)),start:start})
    } else blocks.push({kind:'text',text:line,level:0,start:start})
  }
  return blocks
}

export function spokenText(source: string): string {
  return markdownBlocks(source).map(block => {
    const text = block.cells?.join('，') ?? block.text
    return block.kind === 'code' ? text : markdownInline(text).map(span => span.text).join('')
  }).join('\n').trim()
}

export function displayBlocks(text: string): MarkdownBlock[][] {
  const groups: MarkdownBlock[][] = []
  for (const block of markdownBlocks(text)) {
    if (block.kind === 'table' && !block.level && groups.length) groups[groups.length - 1].push(block)
    else groups.push([block])
  }
  return groups
}


export interface DocumentTarget {
  path: string
  kind: string
  line: number
  anchor: string
}

export function mediaKind(path: string): string {
  let name = path.trim().replace(/^<(.+)>$/,'$1').split(/[?#]/)[0]
  try { name = decodeURIComponent(name) } catch (_) { /* Match an authored literal extension. */ }
  if (/\.(apng|avif|bmp|gif|ico|heic|heif|jfif|jpe?g|png|svg|tiff?|webp)$/i.test(name)) return 'image'
  if (/\.(avi|m2t|m2ts|m4v|mkv|mov|mp4|ogv|webm)$/i.test(name)) return 'video'
  return ''
}

// Resolve against the file's directory, then rebase onto the paired project's cwd.
// Never interpret Studio file paths as local device URIs.
export function documentTarget(root: string, doc: string, href: string, imageEmbed: boolean = false): DocumentTarget | undefined {
  if (!href || href.length > 4096 || /[\u0000-\u001f\u007f]/.test(href)) return undefined
  if (markdownLink(href)) return {path:href,kind:mediaKind(href) || (imageEmbed ? 'image' : 'web'),line:0,anchor:''}
  if (!root || root === '/' || /[\u0000-\u001f]/.test(doc)) return undefined
  if (/^[a-zA-Z][\w+.-]*:(?!\d+(?::\d+|[-–]\d+)?(?:[#?]|$))/.test(href) || /^(?:\\\\|\/\/)/.test(href)) return undefined
  const raw = href.split('#')[0].split('?')[0]
  let path = ''
  let fragment = ''
  try {
    path = decodeURIComponent(raw).replace(/\\/g,'/')
    if (href.includes('#')) fragment = decodeURIComponent(href.slice(href.indexOf('#')+1))
  } catch (_) { return undefined }
  if (/[\u0000-\u001f\u007f]/.test(path+fragment) || /^(?:[a-z][\w+.-]*:(?!\d+(?::\d+|[-–]\d+)?(?:[#?]|$))|\/\/|~\/)/i.test(path)) return undefined
  const location = path.match(/:(\d+)(?::\d+|[-–]\d+)?$/)
  const line = Number(location?.[1] || fragment.match(/^L(\d+)(?:C\d+)?(?:[-–]L?\d+(?:C\d+)?)?$/i)?.[1] || '0')
  if (!Number.isSafeInteger(line)) return undefined
  if (location) path = path.slice(0,-location[0].length)
  const base = root.replace(/\/+$/,'')
  if (!raw && !fragment) return undefined
  const absolute = path.startsWith('/')
  if (absolute && !path.startsWith(base+'/')) return undefined
  const segments = absolute ? [] : doc.split('/').slice(0,-1)
  if (!raw && fragment) path = doc.split('/').pop() || ''
  if (!path) return undefined
  for (const part of (absolute ? path.slice(base.length+1) : path).split('/')) {
    if (!part || part === '.') continue
    if (part === '..') {
      if (!segments.length) return undefined
      segments.pop()
    } else segments.push(part)
  }
  const file = segments.join('/')
  if (!file || /[\u0000-\u001f\u007f]/.test(file)) return undefined
  return {path:file,kind:mediaKind(file) || (imageEmbed && !/\.[a-z0-9]+$/i.test(file) ? 'image' : 'file'),line:line,anchor:line ? '' : fragment}
}

export interface RichPart { spans: MarkdownSpan[]; media?: MarkdownSpan }

export function inlineParts(value: string): RichPart[] {
  const parts: RichPart[] = []
  let spans: MarkdownSpan[] = []
  for (const item of markdownInline(value)) {
    if (item.kind !== 'embed' && item.kind !== 'media') {
      spans.push(item)
      continue
    }
    if (spans.length) parts.push({spans:spans})
    parts.push({spans:[],media:item})
    spans = []
  }
  if (spans.length) parts.push({spans:spans})
  return parts
}

// apps/mobile/src/features/threads/markdownImageSize.ts
export interface ImageFrame { width: number; height: number }

export function imageFrame(width: number,height: number,available: number): ImageFrame | null {
  if (!Number.isFinite(width) || !Number.isFinite(height) || !Number.isFinite(available) ||
    width <= 0 || height <= 0 || available <= 0) return null
  const scale = Math.min(1,available/width,480/width,480/height)
  return {width:width*scale,height:height*scale}
}
