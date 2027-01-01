// Android reference: apps/mobile/src/features/files/{fileTree,useFileTreeEntries,FileTreeBrowser}.
export interface TreeEntry { path: string; kind: string; ignored?: boolean }
export interface VisibleEntry {
  path: string; name: string; kind: string; depth: number; expanded: boolean; ignored: boolean
}
export interface FileTreeQuery { cwd: string; directoryPath: string }
export interface FileSearchQuery { cwd: string; query: string; limit: number }

export function readablePath(path: string): boolean {
  if (typeof path !== 'string' || /[\\\u0000-\u001f]/.test(path) || path.startsWith('/')) return false
  return !path || path.split('/').every((part: string) => part !== '..' && part !== '.' && !!part)
}

export function listDirectoryInput(cwd: string, path: string): FileTreeQuery {
  if (!cwd || !readablePath(path)) throw new Error('目录无效')
  // The server treats a missing directoryPath as a recursive workspace scan.
  return {cwd:cwd,directoryPath:path}
}

export function directoryChildren(entries: TreeEntry[], path: string): TreeEntry[] {
  const seen = new Set<string>()
  const result: TreeEntry[] = []
  for (const entry of entries) {
    if (!entry?.path || !readablePath(entry.path) || seen.has(entry.path) ||
      (entry.kind !== 'directory' && entry.kind !== 'file')) continue
    const parent = entry.path.slice(0,Math.max(0,entry.path.lastIndexOf('/')))
    if (parent !== path) continue
    seen.add(entry.path)
    result.push(entry)
  }
  return result
}

interface FileNode { row: VisibleEntry; children: Map<string,FileNode> }
const nameSort = new Intl.Collator(undefined,{numeric:true,sensitivity:'base'})

function appendRows(output: VisibleEntry[], children: Map<string,FileNode>): void {
  const ordered = Array.from(children.values()).sort((a: FileNode,b: FileNode) =>
    a.row.kind === b.row.kind ? nameSort.compare(a.row.name,b.row.name) : a.row.kind === 'directory' ? -1 : 1)
  for (const child of ordered) {
    output.push(child.row)
    if (child.row.expanded) appendRows(output,child.children)
  }
}

export function visibleFileTree(entries: TreeEntry[], expanded: Set<string>, matches: Set<string> | null): VisibleEntry[] {
  const root = new Map<string,FileNode>()
  const visible = new Set<string>()
  if (matches) {
    for (const path of matches) {
      if (!path || !readablePath(path)) continue
      let part = ''
      for (const name of path.split('/')) {
        part = part ? part + '/' + name : name
        visible.add(part)
      }
    }
  }
  for (const entry of entries) {
    if (!entry?.path || !readablePath(entry.path) || (matches && !visible.has(entry.path))) continue
    let branch = root
    let key = ''
    const parts = entry.path.split('/')
    for (let depth = 0; depth < parts.length; depth++) {
      const name = parts[depth]
      key = key ? key + '/' + name : name
      const leaf = depth === parts.length-1
      const kind = leaf ? entry.kind : 'directory'
      let node = branch.get(name)
      if (!node) {
        const row: VisibleEntry = {path:key,name:name,kind:kind,depth:depth,
          expanded:kind === 'directory' && (!!matches || expanded.has(key)),ignored:false}
        node = {row:row,children:new Map<string,FileNode>()}
        branch.set(name,node)
      }
      if (leaf) {
        node.row.ignored = node.row.ignored || entry.ignored === true
        node.row.kind = kind
        node.row.expanded = kind === 'directory' && (!!matches || expanded.has(key))
      }
      if (!node.row.expanded) break
      branch = node.children
    }
  }
  const rows: VisibleEntry[] = []
  appendRows(rows,root)
  return rows
}
