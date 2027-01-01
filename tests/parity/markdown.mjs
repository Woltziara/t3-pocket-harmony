import { file } from './paths.mjs'
import { readFileSync, existsSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { registerHooks } from 'node:module'
import assert from 'node:assert/strict'
const { maskMarkdownFrontmatter }=await import(file('android/packages/shared/src/markdownFrontmatter.ts'))
const { resolveMarkdownLinkPath }=await import(file('android/packages/shared/src/fileLinks.ts'))
const { displayBlocks, documentTarget, inlineParts }=await import(file('candidate/entry/src/main/ets/Markdown.ts'))
// This dependency is not used for parsing file paths. Fail loudly if reached.
registerHooks({resolve(s,c,n){
  if(s==='micromark-util-decode-string')return {shortCircuit:true,url:'data:text/javascript,export function decodeString(){throw Error("unavailable")}'}
  return n(s,c)
}})
const { parseMarkdownFileLink }=await import(file('android/packages/shared/src/markdownLinks.ts'))
for(const p of ['android/packages/shared/src/markdownFrontmatter.ts','android/packages/shared/src/markdownLinks.ts','android/packages/shared/src/fileLinks.ts','android/apps/mobile/src/features/files/FileMarkdownPreview.tsx','candidate/entry/src/main/ets/Markdown.ts','candidate/entry/src/main/ets/pages/Workspace.ets']){
  console.log(createHash('sha256').update(readFileSync(file(p))).digest('hex'),p)
}
const workspace=readFileSync(file('candidate/entry/src/main/ets/pages/Workspace.ets'),'utf8')
const helper=file('candidate/entry/src/main/ets/FilePreview.ts')
const current=existsSync(helper)
const prepare=current?(await import(helper)).markdownPreview:x=>x
assert(workspace.includes(current?'this.textBlocks(markdownPreview(this.file.contents))':'this.textBlocks(this.file.contents)') && workspace.includes('displayBlocks(source.slice(0,160000))'),'review Markdown preview preprocessing')
let errors=0
function compare(test,android,harmony){
  const same=JSON.stringify(android)===JSON.stringify(harmony)
  console.log(JSON.stringify({test,android,harmony,same}))
  if(!same) errors++
}
for(const source of ['# Body','title: visible\n# Body','---\ntitle: internal\n---\n# Body','\uFEFF---\r\ntitle: internal\r\n...\r\n# Body','---\ntitle: open\n# Body']){
  const a=maskMarkdownFrontmatter(source)
  const h=displayBlocks(prepare(source).slice(0,160000)).flat().map(block=>block.text).join('\n')
  if(current) assert.equal(prepare(source),a)
  assert(a.includes('Body')&&h.includes('Body'))
  compare(source,{title:a.includes('title:')},{title:h.includes('title:')})
}
for(const href of ['./quick.md','../src/a.ts#L12C3','../src/a.ts:3','../src/hello%20world.ts#L2-L4']){
  const file=parseMarkdownFileLink(href)
  assert(file)
  const expected=resolveMarkdownLinkPath(file.path,'/fixture/docs')
  const span=inlineParts('[read]('+href+')')[0].spans[0]
  assert.equal(span.kind,'relative')
  const actual=documentTarget('/fixture','docs/index.md',span.url)
  compare(href,[expected,file.line||0],['/fixture/'+actual?.path,actual?.line])
}
console.log('Differences:',errors)
if(errors)process.exitCode=1

if(process.exitCode===1)console.log('PARITY_DIFFERENCE')
