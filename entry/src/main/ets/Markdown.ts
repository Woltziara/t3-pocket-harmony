export interface MarkdownBlock {
  kind: string
  text: string
  level: number
  start: number
  language?: string
  cells?: string[]
}
export interface MarkdownSpan { kind: string; text: string; url?: string }

export function markdownLink(url: string): boolean {
  return /^https:\/\/[a-zA-Z0-9.-]+(?::[0-9]{1,5})?(?:[/?#][^\s\\\u0000-\u001f\u007f]*)?$/.test(url)
}

export function markdownInline(text: string): MarkdownSpan[] {
  const spans: MarkdownSpan[] = []
  const syntax = /\\([\\`*_[\]~!])|(`+)(.*?)\2|(!?)\[([^\]\n]+)\]\(([^\s()]+)\)|(\*\*|__|~~|\*|_)(\S(?:.*?\S)?)\7/g
  let offset = 0
  for (let match = syntax.exec(text); match; match = syntax.exec(text)) {
    if (offset < match.index) spans.push({kind:'text',text:text.slice(offset,match.index)})
    if (match[1]) spans.push({kind:'text',text:match[1]})
    else if (match[2]) spans.push({kind:'code',text:match[3]})
    else if (match[5]) {
      const safe = markdownLink(match[6])
      const label = match[4] ? '图片 · ' + match[5] : match[5]
      spans.push(safe ? {kind:'link',text:label,url:match[6]} : {kind:'text',text:match[0]})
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
        blocks.push({kind:'table',text:line,level:1,start:start,cells:headers})
        row++
        while (row + 1 < lines.length && lines[row+1].includes('|')) {
          const body = tableCells(lines[row+1])
          if (body.length !== headers.length) break
          row++
          blocks.push({kind:'table',text:lines[row],level:0,start:row,cells:body})
        }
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
