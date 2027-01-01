// Replay known faults in a temporary candidate. Never modify the actual app.
import assert from 'node:assert/strict'
import {mkdtempSync,writeFileSync,readFileSync,mkdirSync,rmSync} from 'node:fs'
import {join} from 'node:path'
import {tmpdir} from 'node:os'
import {spawnSync} from 'node:child_process'
const tmp=mkdtempSync(join(tmpdir(),'bubble-probe-'))
try{
  const root=join(import.meta.dirname,'../../entry/src/main/ets')
  const dir=join(tmp,'entry/src/main/ets')
  mkdirSync(join(dir,'pages'),{recursive:true})
  const page='pages/Index.ets'
  const src=readFileSync(join(root,page),'utf8')
  writeFileSync(join(dir,'Wire.ts'),readFileSync(join(root,'Wire.ts')))
  function check(source,status,expected){
    writeFileSync(join(dir,page),source)
    const r=spawnSync(process.execPath,[join(import.meta.dirname,'bubble.mjs'),process.argv[2],tmp],{encoding:'utf8'})
    assert.equal(r.status,status,r.stderr+r.stdout)
    assert.match(r.stdout+r.stderr,expected)
  }
  const fixed=src.replace(".constraintSize({maxWidth:m.type === 'user_message' ? '85%' : '100%'})",
    ".width(m.type === 'user_message' ? '85%' : '100%')")
  check(fixed,1,/widthMode max fixed DIFF/)
  check(src.replace(".constraintSize({maxWidth:'100%'}).wordBreak(WordBreak.BREAK_WORD)",''),1,/explicitBodyWidth true false DIFF/)
  check(src.replace('top:8.75,bottom:8.75','top:8.75,bottom:44'),1,/bottomInset .* DIFF/)
  check(src.replace(".height(28).width(28).fontSize(13).id('user-copy-message')",
    ".height(36).width(36).fontSize(13).id('user-copy-message')"),1,/copySize 28 36 DIFF/)
  check(src,0,/widthMode max max MATCH/)
  check(src.replace('  bubble(m:', '  renamedBubble(m:'),2,/UNVERIFIED bubble/)
  console.log('PASS: missing text constraint, matching sample, missing builder')
}finally{rmSync(tmp,{recursive:true,force:true})}
