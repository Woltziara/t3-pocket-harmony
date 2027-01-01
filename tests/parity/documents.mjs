import { file } from './paths.mjs'
import { readFileSync, existsSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { createHash } from 'node:crypto'
import assert from 'node:assert/strict'
const delimiter=await import(file('android/packages/shared/src/delimitedPreview.ts'))
const image=await import(file('android/packages/shared/src/image.ts'))
const media=await import(file('android/packages/shared/src/mediaPreview.ts'))
const video=await import(file('android/packages/shared/src/video.ts'))
const md=await import(file('candidate/entry/src/main/ets/Markdown.ts'))
const { readablePath }=await import(file('candidate/entry/src/main/ets/FileTree.ts'))
const read = p => {
  const text = readFileSync(file(p),'utf8')
  console.log(createHash('sha256').update(text).digest('hex'),p)
  return (start,end)=>text.split('\n').slice(start-1,end).join('\n')
}
const files='android/apps/mobile/src/features/files/'
const screen=read(files+'ThreadFilesRouteScreen.tsx')
const path=read(files+'filePath.ts')
const preview=read('android/packages/shared/src/filePreview.ts')
const ws=read('candidate/entry/src/main/ets/pages/Workspace.ets')
for(const p of ['android/packages/shared/src/delimitedPreview.ts','candidate/entry/src/main/ets/Markdown.ts','candidate/entry/src/main/ets/FileTree.ts']) read(p)
const compile=(code,bindings)=>Function(...Object.keys(bindings),'return ('+stripTypeScriptTypes('()=>{\n'+code.replace(/^export /gm,'')+'\n}')+')()')(...Object.values(bindings))
// Extract the paired source portions, excluding the unrelated Schema decoder.
const original=compile([
  preview(67,224),preview(294,344),path(122,136),screen(224,234),
  'function run(relativePath, targetLine, contents){const modeOverride=null;',
  screen(722,745),screen(998,998),
  'const delimiter=filePreviewDelimiter({name:relativePath});',
  'return {mode:resolvedActiveMode,toggle:canToggleMode,table:resolvedActiveMode==="preview" && delimiter ? parseDelimitedPreview(contents,delimiter,{inputComplete:true}):undefined}}',
  'return run'
].join('\n'),{...delimiter,...media,...image,...video})
// Execute readFile with an in-memory read and no-op scrolling. Evaluate actual
// ArkUI conditions; fail if the extracted builder no longer has the same shape.
const workspace=ws(1,Infinity)
const method=workspace.match(/^  async readFile\([\s\S]*?^  \}$/m)?.[0]
const helper='candidate/entry/src/main/ets/FilePreview.ts'
const current=existsSync(file(helper))
if(current) read(helper)
const helpers=current?await import(file(helper)):{}
const button=workspace.match(/if \(([^\n]+)\) \{\n\s*Button\(this.preview(?:Markdown|File)/)[1]
const mediaBranch=workspace.match(/if \(([^\n]+)\) \{\n\s*DocumentMedia\(\{session:this.session,root:this.project.workspaceRoot \|\| '',documentPath:''/)[1]
const tableBranch=current?workspace.match(/else if \(([^\n]+)\) this.tableBlocks\(this.file.table\)/)[1]:'false'
const previewBranch=current?workspace.match(/else if \(([^\n]+)\) this.textBlocks\(markdownPreview\(this.file.contents\)\)/)[1]:workspace.match(/else if \(([^\n]+)\) this.textBlocks\(this.file.contents\)/)[1]
assert(method)
const paged=workspace.includes('this.sourceWindow(this.file.contents)')
if(paged){
  assert.match(workspace,/Text\(contents.slice\(0,160000\)\)\.width/)
  assert.match(workspace,/this\.sourcePage\+\+/)
  assert.match(workspace,/this\.sourcePage--/)
}else assert.match(workspace,/Text\(this.file.contents.slice\(0,160000\)\)\.width/)
const fixture=compile([
  'class Page {revision=0; project={workspaceRoot:"/fixture"}; scrollDocument(){}',
  ...(paged ? [workspace.match(/^  setSource\([\s\S]*?^  \}/m)[0]]:[]),
  method,
  'getTable(){return ('+tableBranch+') ? this.file.table : undefined}',
  'resolve(){return {mode:('+mediaBranch+') || this.getTable() || ('+previewBranch+') ? "preview":"source",toggle:!!('+button+')}}',
  '} return Page'
].join('\n'),{...md,...helpers,readablePath,studioRead:async (session,method,payload)=>{
  assert.equal(method,'projects.readFile')
  assert.equal(payload.relativePath,session.name)
  return {relativePath:session.name,contents:session.contents,truncated:false}
}})
const rows=[
  ['notes.txt','hello'],['manual.MD','# Header'],['guide.mkd','## 文档'],
  ['sales.csv','name,amount\n"Lee, A",7'],['numbers.CSV','a;b\n1;2,5'],['list.tsv','a\tb\n1\t2'],
  ['bom.csv','\uFEFF\n\na,b\n1,2'],['sales.csv','name,amount\n"Lee, A",7',2],
  ['large.csv','a,b\n'+'1,2\n'.repeat(100)],['cell.csv','a,b\n1,'+'x'.repeat(1999)+'😊']
]
if(current) rows.push(
  ['quotes.csv','a,b\r\n"one""two","line\nbreak"\r\n'],
  ['wide.csv',Array.from({length:31},(_,i)=>String(i)).join(',')],
  ['empty.tsv',''],['open.csv','a,b\n"unfinished'],
  ['quoted.csv','"a;b";"value"\r\n"x";"3,14"'],
  ['line.tsv','one\ttwo\n3\t4',1]
)
let differences=0
for(const [name,contents,line=null] of rows){
  const expected=original(name,line,contents)
  const page=new fixture()
  page.session={name,contents}
  await page.readFile(name,line??0)
  assert.equal(page.file?.contents,contents)
  const actual=page.resolve()
  const fields=['mode','toggle'].filter(key=>expected[key]!==actual[key])
  if(actual.mode==='preview' && expected.table) {
    try { assert.deepEqual(page.getTable(),expected.table) }
    catch(error) { fields.push('table'); console.error(error.message.slice(0,400)) }
  }
  if(actual.toggle && current) {
    const toggle=workspace.match(/this.previewFile = !this.previewFile/)[0]
    const switchView=Function(toggle)
    switchView.call(page)
    assert.notEqual(page.resolve().mode,actual.mode)
    switchView.call(page)
    assert.deepEqual(page.resolve(),actual)
  }
  if(fields.length) differences++
  const table=expected.table
  console.log(JSON.stringify({name,line,android:{mode:expected.mode,toggle:expected.toggle,table:table && (name==='large.csv'||name==='cell.csv'?{rows:table.rows.length,cellLength:table.rows.at(-1).at(-1).length,truncated:table.truncated}:table)},harmony:actual,fields}))
}
console.log('Differences:',differences,'of',rows.length)
if(differences) process.exitCode=1

if(process.exitCode===1)console.log('PARITY_DIFFERENCE')
