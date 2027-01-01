export function markdownPreview(source: string): string {
  // Keep line and character positions aligned with the unmodified source.
  const header = /^\uFEFF?---[ \t]*(?:\r\n?|\n)(?:[\s\S]*?(?:\r\n?|\n))??(?:---|\.\.\.)[ \t]*(?=[\r\n]|$)/
  return source.replace(header, (block: string) => block.replace(/[^\r\n]/g, ' '))
}

export function isTableFile(path: string): boolean {
  return /\.(csv|tsv)$/i.test(path)
}

export interface TablePreview {
  rows: string[][]
  truncated: boolean
}

// Compare the header and subsequent records outside quotes. A decimal comma in
// a semicolon-separated amount must not create a new column.
function csvSeparator(text: string): string {
  if (/^(?:sep=;|"sep=;")[\r\n]/i.test(text)) return ';'
  let quoted = false
  let separator = ''
  let hint = ''
  let matched = false
  let commas = 0
  let semis = 0
  let decimals = 0
  let headerCommas = -1
  let headerSemis = -1
  for (let i = 0; i <= text.length; i++) {
    const c = text.charAt(i)
    if (quoted) {
      if (c !== '"') continue
      if (text.charAt(i+1) === '"') { i++; continue }
      quoted = false
      const next = text.charAt(i+1)
      if (!separator && (next === ',' || next === ';')) return next
      if (!hint && (next === separator || /[\r\n]/.test(next))) hint = separator
    } else if (c === '"' && (i === 0 || /[,;\r\n]/.test(text.charAt(i-1)))) {
      quoted = true
    } else if (c === ',' || c === ';') {
      separator = c
      if (c === ';') semis++
      else {
        commas++
        if (/\d/.test(text.charAt(i-1)) && /\d/.test(text.charAt(i+1))) decimals++
      }
    } else if (!c || c === '\r' || c === '\n') {
      if (!commas && !semis && i > 0 && /[\r\n]/.test(text.charAt(i-1))) continue
      if (headerCommas < 0) {
        if (!semis) return ','
        headerCommas = commas
        headerSemis = semis
      } else {
        if (semis !== headerSemis) return !headerCommas && semis && commas === decimals ? ';' : ','
        if (!headerCommas || commas !== headerCommas) return ';'
        matched = true
      }
      separator = ''
      commas = 0
      semis = 0
      decimals = 0
    }
  }
  return hint || (!matched && headerSemis > headerCommas ? ';' : ',')
}

export function tablePreview(path: string, contents: string): TablePreview {
  const text = contents.replace(/^\uFEFF?[\r\n]*/, '')
  const delimiter = /\.tsv$/i.test(path) ? '\t' : csvSeparator(text)
  const rows: string[][] = []
  let row: string[] = []
  let quoted = false
  let cell = ''
  let overflow = false
  let truncated = false
  for (let i = 0; i <= text.length; i++) {
    const c = text.charAt(i)
    if (c === '"' && (quoted || !cell.length)) {
      if (quoted && text.charAt(i+1) === '"') i++
      else {
        quoted = !quoted
        continue
      }
    }
    if (!c || (!quoted && (c === delimiter || c === '\r' || c === '\n'))) {
      if (!text.length) break
      overflow = false
      if (row.length < 30) row.push(cell)
      else truncated = true
      cell = ''
      if (c === delimiter) continue
      rows.push(row)
      row = []
      if (c === '\r' && text.charAt(i+1) === '\n') i++
      if (i >= text.length - 1 || rows.length === 100) {
        return {rows:rows, truncated:truncated || quoted || i < text.length - 1}
      }
    } else if (!overflow && cell.length < 2000) {
      cell += c
    } else {
      if (cell.length === 2000 && /[\uD800-\uDBFF]/.test(cell[1999]) && /[\uDC00-\uDFFF]/.test(c)) {
        cell = cell.slice(0,1999)
      }
      overflow = true
      truncated = true
    }
  }
  return {rows:rows,truncated:truncated}
}

export function documentKind(path:string):string {
  if (/\.epub$/i.test(path)) return 'epub'
  if (/\.pdf$/i.test(path)) return 'pdf'
  if (/\.html?$/i.test(path)) return 'html'
  if (/\.svg$/i.test(path)) return 'svg'
  if (/\.(mp3|wav|wave|ogg|oga|flac|aac|m4a|m4b|m4r|opus|aiff|webm-audio|weba)$/i.test(path)) return 'audio'
  return ''
}

export function sourceFragments(contents:string, line:number):string[] {
  const text=contents.slice(0,160000)
  if (!Number.isSafeInteger(line) || line < 1) return [text]
  const lines=text.replace(/\r\n?/g,'\n').split('\n')
  if (line > lines.length) return [text]
  return [lines.slice(0,line-1).join('\n'),lines[line-1],lines.slice(line).join('\n')]
}

export const FULL_THREAD_FILE_BYTES = 8 * 1024 * 1024

export function validFullTextLength(header:string, actual:number):boolean {
  return /^[0-9]+$/.test(header) && Number(header) === actual && actual <= FULL_THREAD_FILE_BYTES
}

// Keep the text node bounded without hiding the rest of the loaded document.
export function sourcePages(contents:string):number[] {
  const offsets:number[]=[0]
  let pos=0
  while(pos+160000<contents.length) {
    const end=pos+160000
    const last=contents.lastIndexOf('\n',end-1)
    const high=contents.charCodeAt(end-1)
    pos=last>=pos+80000 ? last+1 : high>=0xd800 && high<=0xdbff ? end-1 : end
    offsets.push(pos)
  }
  return offsets
}
