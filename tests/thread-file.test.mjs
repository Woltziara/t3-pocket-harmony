import {test} from 'node:test'
import {resolve} from 'node:path'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {deflateRawSync,inflateRawSync,crc32} from 'node:zlib'
import {stripTypeScriptTypes} from 'node:module'
import {bookEntries,bookSections,bookText,bookPackage,staticDocument} from '../entry/src/main/ets/BookPreview.ts'
import * as view from '../entry/src/main/ets/FilePreview.ts'
import * as markdown from '../entry/src/main/ets/Markdown.ts'
import {readablePath} from '../entry/src/main/ets/FileTree.ts'

const decode=bytes=>new TextDecoder().decode(bytes)
const toBuffer=bytes=>bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength)
const inflate=async(data,n)=>toBuffer(inflateRawSync(new Uint8Array(data),{maxOutputLength:n}))
function makeBook(records) {
  const sections=[]
  const directory=[]
  let offset=0
  for(const [path,value,compress] of records){
    const body=Buffer.from(value)
    const name=Buffer.from(path)
    const data=compress?deflateRawSync(body):body
    const header=Buffer.alloc(30)
    header.writeUInt32LE(0x04034b50)
    header.writeUInt16LE(compress?8:0,8)
    header.writeUInt32LE(crc32(body),14)
    header.writeUInt32LE(data.length,18)
    header.writeUInt32LE(body.length,22)
    header.writeUInt16LE(name.length,26)
    const row=Buffer.alloc(46)
    row.writeUInt32LE(0x02014b50)
    header.copy(row,8,6,28)
    row.writeUInt32LE(offset,42)
    directory.push(row,name)
    sections.push(header,name,data)
    offset+=header.length+name.length+data.length
  }
  const footer=Buffer.alloc(22)
  footer.writeUInt32LE(0x06054b50)
  footer.writeUInt16LE(records.length,8)
  footer.writeUInt16LE(records.length,10)
  footer.writeUInt32LE(Buffer.concat(directory).length,12)
  footer.writeUInt32LE(offset,16)
  return toBuffer(Buffer.concat([...sections,...directory,footer]))
}
const container=['META-INF/container.xml','<container><rootfiles><rootfile full-path="OPS/book.opf" /></rootfiles></container>',true]
const spine=['OPS/book.opf','<manifest><item media-type="application/xhtml+xml" href="chapter%20one.xhtml" id="first"/><item id="second" href="end.xhtml" media-type="text/html"/></manifest><spine><itemref idref="second"/><itemref idref="first"/></spine>',false]
const first=['OPS/chapter one.xhtml','<h1>Section 1</h1><p>A &amp; B</p>',true]
const last=['OPS/end.xhtml','<h2>Section 2</h2><p>Final page</p>',false]
test('stored and compressed EPUB sections follow spine order instead of archive or directory order',async()=>{
  const data=makeBook([container,spine,first,last])
  const index=bookEntries(data,decode)
  const text=path=>bookText(data,index,path,inflate,decode)
  const path=bookPackage(await text(container[0]))
  const order=bookSections(path,await text(path),index)
  assert.deepEqual(order.map(row=>row.path),[last[0],first[0]])
  assert.deepEqual(staticDocument(await text(order[1].path)),[{kind:'title',text:'Section 1'},{kind:'body',text:'A & B'}])
})
test('corrupt, encrypted, duplicate, oversized and escaping book entries fail closed',async()=>{
  for(const name of ['../escape','a/../x','C:abc','/tmp/file','https://foreign.test','a\\x',container[0]]) {
    assert.throws(()=>bookEntries(makeBook([container,[name,'bad']]),decode))
  }
  const data=makeBook([container,spine])
  const entries=bookEntries(data,decode)
  const item=entries.get(spine[0])
  assert.throws(()=>bookEntries(data.slice(0,-1),decode))
  const encrypted=data.slice(0)
  new DataView(encrypted).setUint16(6,1,true)
  assert.throws(()=>bookEntries(encrypted,decode))
  const broken=data.slice(0)
  new Uint8Array(broken)[item.offset]^=1
  await assert.rejects(bookText(broken,entries,spine[0],inflate,decode))
  for(const update of [{method:99},{size:2*1024*1024+1},{compressed:1,size:2000}]) {
    const poisoned=new Map(entries)
    poisoned.set(spine[0],{...item,...update})
    await assert.rejects(bookText(data,poisoned,spine[0],()=>assert.fail('must reject before inflation'),decode))
  }
  for(const href of ['https://a.example/document','../../escape','%2fabsolute','javascript:alert(1)']) {
    assert.throws(()=>bookSections('OPS/book.opf','<item id="x" media-type="text/html" href="'+href+'"/><itemref idref="x"/>',entries))
  }
})
test('static preview yields native text only, with headings, whitespace, lists and alternative text',()=>{
  const html='<head><title>hide</title></head><h1>Guide</h1><p onclick="hide()">A &lt; B &#x4e2d;</p>'+
    '<script>fetch("https://outside.example")</script><iframe src="file:///private"></iframe>'+
    '<style>@import "outside"</style><img alt="local" src="file:///private"><a href="intent://outside"> text</a>'+
    '<pre>a\n    b</pre><ul><li>First</li><li>Second</li></ul>'
  const blocks=staticDocument(html)
  assert.deepEqual(blocks.map(row=>row.text),['Guide','A < B 中','[local] text','a\n    b','• First','• Second'])
  assert.doesNotMatch(JSON.stringify(blocks),/outside|hide|file:|private|onclick/)
  assert.equal(staticDocument('<p>x</p>'.repeat(601)).at(-1).kind,'notice')
})
test('source fragments keep blank and CRLF lines and refuse invalid locations',()=>{
  for(const line of [0,-1,1.5,4,NaN]) assert.deepEqual(view.sourceFragments('a\r\n\r\nc',line),['a\r\n\r\nc'])
  assert.deepEqual(view.sourceFragments('a\r\n\r\nc',2),['a','','c'])
  assert.deepEqual(view.sourceFragments('a\rb\rc',3),['a\nb','c',''])
  assert.deepEqual(view.sourceFragments('a\nb\nc',1),['','a','b\nc'])
  assert.equal(view.sourceFragments('x'.repeat(160001)+'\nend',2).length,1)
})

const source=readFileSync('entry/src/main/ets/pages/Workspace.ets','utf8')
function controller(method,bindings) {
  const body=source.match(new RegExp('^  (?:async )?'+method+'\\([\\s\\S]*?^  \\}','m'))[0]
  const code=stripTypeScriptTypes('class Page {\n'+body+'\n}')
  return Function(...Object.keys(bindings),code+'\nreturn Page.prototype.'+method)(...Object.values(bindings))
}
function page(){
  const calls=[]
  const fixture={...view,...markdown,readablePath,studioRead:async(s,method,input)=>{
    calls.push([method,input.relativePath])
    if(input.relativePath==='missing') throw new Error('fixture missing')
    return {relativePath:input.relativePath,contents:'first\nsecond\nlast',truncated:false}
  }}
  return {calls,setSource:controller('setSource',fixture),project:{workspaceRoot:'/fixture'},visits:[],revision:0,directoryScroll:{currentOffset:()=>({yOffset:116})},
    scrollDocument(y){this.y=y},readFile:controller('readFile',fixture),toggleDocument:controller('toggleDocument',fixture),
    back:controller('back',fixture)}
}
test('actual readFile loads text lazily and restores the matching source mode, position, chapter and wrap state',async()=>{
  const current=page()
  await current.readFile('documents/ebook.EPUB')
  assert.equal(current.previewFile,true)
  current.chapter=3
  await current.readFile('guide.HTML')
  assert.equal(current.previewFile,true)
  assert.equal(current.calls.length,0)
  current.wrapSource=false
  await current.toggleDocument()
  assert.equal(current.previewFile,false)
  assert.deepEqual(current.calls,[['projects.readFile','guide.HTML']])
  await current.readFile('sales.csv',2)
  assert.equal(current.previewFile,false)
  assert.equal(current.focusLine,2)
  current.wrapSource=true
  current.back()
  assert.equal(current.wrapSource,false)
  assert.equal(current.file.relativePath,'guide.HTML')
  assert.equal(current.y,116)
  await current.toggleDocument()
  await current.toggleDocument()
  assert.equal(current.calls.length,2)
  current.back()
  assert.equal(current.chapter,3)
  assert.equal(current.file.relativePath,'documents/ebook.EPUB')
  assert.equal(current.previewFile,true)
})
test('link error retains the old page and navigation, late source reads never replace a newer file',async()=>{
  const current=page()
  await current.readFile('src/main.ts',2)
  await current.readFile('missing',31,'retry')
  assert.equal(current.failedLine,31)
  assert.equal(current.failedAnchor,'retry')
  assert.equal(current.file.relativePath,'src/main.ts')
  assert.equal(current.visits.length,0)
  await current.readFile('image.png')
  const stale=current.toggleDocument()
  const now=current.readFile('audio.mp3')
  await Promise.all([stale,now])
  assert.equal(current.file.relativePath,'audio.mp3')
  assert.equal(current.previewFile,true)
  assert.equal(current.busy,false)
})

if(process.env.FILE_ANDROID_SOURCE){
  const base=resolve(process.env.FILE_ANDROID_SOURCE)+'/packages/shared/src/'
  const shared=await import(base+'mediaPreview.ts')
  const path=readFileSync(base+'filePreview.ts','utf8')
  const htmlAndPdf=Function(stripTypeScriptTypes(path.slice(path.indexOf('export const WORKSPACE_BROWSER_PREVIEW_EXTENSIONS'),path.indexOf('export function isWorkspaceVideoPreviewPath')).replace(/^export /gm,''))+'\nreturn isWorkspaceBrowserPreviewPath')()
  test('frozen browser and audio classification agrees on mixed-case names and unsupported suffixes',()=>{
    for(const ext of ['mp3','wav','wave','ogg','oga','flac','aac','m4a','m4b','m4r','opus','aiff','webm-audio','weba','webm','mp4','md','html','htm','pdf','xhtml','epub','mp3?A']) {
      for(const name of ['demo.'+ext,'x/y.'+ext.toUpperCase()]) {
        assert.equal(view.documentKind(name)==='audio',shared.isWorkspaceAudioPreviewPath(name),name)
        assert.equal(['html','pdf'].includes(view.documentKind(name)),htmlAndPdf(name),name)
      }
    }
  })
}
