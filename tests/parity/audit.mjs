// Node 26. Use trusted, local source trees only. A pass here is scoped to these probes.
import { readFileSync as read, readdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { spawnSync, execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import assert from 'node:assert/strict'
const here=import.meta.dirname
const reference='18152825ca2c992d550a70f1820138b0bb88add2'
const sha=bytes=>createHash('sha256').update(bytes).digest('hex')
function inventory(src){
  const matches=[...src.matchAll(/^\s*(\w+): createNativeStackScreen\(\{([\s\S]*?)\bscreen: (\w+),/gm)]
  assert.equal(matches.length,src.match(/createNativeStackScreen\(/g).length,'unparsed registration')
  assert.equal(new Set(matches.map(m=>m[1])).size,matches.length,'duplicate screen')
  return matches.map(m=>[m[1],m[3]])
}
function fingerprint(root){
  const ets='entry/src/main/ets'
  const paths=readdirSync(join(root,ets),{recursive:true,withFileTypes:true}).filter(x=>x.isFile())
    .map(x=>join(x.parentPath,x.name).slice(root.length+1)).sort()
  assert(paths.length)
  return sha(paths.map(p=>sha(read(join(root,p)))+'  '+p+'\n').join(''))
}
function run(){
  if(!process.argv[2]) throw Error('Pass a clean local Android checkout and optional candidate directory')
  const upstream=resolve(process.argv[2]), app=resolve(process.argv[3]??join(here,'../..'))
  const git=(...args)=>execFileSync('git',['-C',upstream,...args],{encoding:'utf8'}).trim()
  assert.equal(git('rev-parse','HEAD'),reference,'check Android revision')
  assert.equal(git('status','--porcelain','--','apps/mobile/src','packages/shared/src','packages/client-runtime/src'),'','dirty reference')
  const stack=read(join(upstream,'apps/mobile/src/Stack.tsx'),'utf8')
  const registered=inventory(stack)
  const matrix=read(join(here,'routes.tsv'),'utf8').trim().split('\n').slice(1).map(x=>x.split('\t'))
  const keys=rows=>rows.map(r=>r.slice(0,2).join(':')).sort()
  assert.deepEqual(keys(matrix),keys(registered),'registration added, removed, renamed or not mapped')
  const changed=matrix.map(row=>[...row]); changed[0][0]+='_changed'
  assert.notDeepEqual(keys(changed),keys(registered),'same count must not hide a replacement')
  assert(matrix.every(r=>r.length===5 && r[3] && r[4]))
  const before=fingerprint(app)
  console.log('Android',reference,'Harmony ETS',before)
  console.log('Registered routes (not verified journeys)',registered.length,Object.fromEntries(
    [...new Set(matrix.map(r=>r[3]))].map(s=>[s,matrix.filter(r=>r[3]===s).length])))
  let status=0
  // The initial ETS snapshot predates SettingsIndex and the queue draft editor.
  // Do not infer a legacy version from missing files or a failed check.
  const original=before==='c260b8b26d5f4ec9d7a92e1c5548c5ebca8f3a352b5c4d69e717f732b359a25d'
  const probes=['usage.mjs','documents.mjs','markdown.mjs']
  if(original){
    console.log('Historical replay: actions-v1, new queue save probe not evaluated')
    probes.push('actions-v1.mjs')
  } else probes.push('actions.mjs','queue-save.mjs')
  for(const file of probes){
    const r=spawnSync(process.execPath,[join(here,file),upstream,app],{encoding:'utf8'})
    process.stdout.write(r.stdout||'')
    if(r.stderr)process.stderr.write(r.stderr)
    const code=r.status===0?0:r.status===1&&r.stdout?.includes('PARITY_DIFFERENCE')?1:2
    console.log(file,['OK','DIFFERENCE','INVALID PROBE'][code])
    status=Math.max(status,code)
  }
  assert.equal(fingerprint(app),before,'candidate changed during tests')
  return status
}
try{process.exitCode=run()}catch(error){console.error(error);process.exitCode=2}
