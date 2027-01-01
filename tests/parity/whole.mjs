// Trusted checkouts only. Runs the actual probes; never executes a generated fix.
import {readFileSync,writeFileSync,mkdtempSync,rmSync} from 'node:fs'
import {join,resolve} from 'node:path'
import {spawnSync} from 'node:child_process'
import {tmpdir} from 'node:os'

const folder=import.meta.dirname
const [checkout,candidate=join(folder,'../..'),report]=process.argv.slice(2)
if(!checkout)throw Error('node tests/parity/whole.mjs ANDROID [CANDIDATE] [REPORT.json]')
const a=resolve(checkout),h=resolve(candidate)
const temp=mkdtempSync(join(tmpdir(),'mobile-contract-'))
const data=join(temp,'anchors.json')
const results=[]
const seen=new Map()
function run(name,routes,argv=[]){
  const res=spawnSync(process.execPath,['--disable-warning=ExperimentalWarning',join(folder,name+'.mjs'),a,h,...argv],
    {encoding:'utf8',maxBuffer:4*1024*1024,timeout:90000})
  const status=res.status===0?'match':res.status===1 && /(?:DIFF|difference|PARITY_DIFFERENCE|mismatch)/i.test(res.stdout)?'difference':'unverified'
  console.log(name,status)
  if(res.stdout)console.log(res.stdout.trim().slice(-800))
  if(status==='unverified')console.error(res.stderr?.slice(0,300)||res.error?.message||res.signal)
  results.push({name,status})
  for(const route of routes){
    if(!seen.has(route))seen.set(route,[])
    seen.get(route).push({name,status})
  }
}
try{
  run('surfaces',[],[data])
  if(results[0].status!=='match')throw Error('Invalid anchors or reference')
  const matrix=JSON.parse(readFileSync(data,'utf8'))
  run('audit',['ThreadFile','Thread','ThreadQueue','Home','SettingsUsage'])
  run('bubble',['Thread'])
  run('bubble-check',[])
  run('list-compare',['Home'])
  run('composer-compare',['Thread','ThreadQueue'])
  run('settings-compare',['SettingsLanguage','SettingsUsage'])
  run('terminal-compare',['ThreadTerminal'])
  run('limits-compare',['ThreadPullRequests','Issue','GitBranches','NewTaskBranch','SettingsScheduledTaskBranch','ThreadFiles'])
  run('files-compare',['ThreadFile'])
  for(const entry of matrix.checks)entry.probes=seen.get(entry.key)??[]
  const mapped=new Set(matrix.checks.filter(c=>c.to).map(c=>c.key))
  for(const route of seen.keys())if(!mapped.has(route))throw Error('stale probe mapping '+route)
  const unprobed=[...mapped].filter(route=>!seen.has(route))
  const summary={registered:matrix.registered,mapped:mapped.size,focusedRoutes:seen.size,withoutFocusedProbe:unprobed.length}
  console.log(summary)
  // Keep each observation attached to its exact endpoint. Report unexecuted controls separately.
  const observed=matrix.checks.filter(c=>c.to&&c.from)
  const discovered=observed.filter(c=>c.eventCounts && Object.keys(c.eventCounts).length)
  for(const c of discovered){
    c.actionDeltas=Object.entries(c.eventCounts).filter(([,counts])=>counts[0]!==counts[1]).map(([key])=>key)
  }
  console.log('Event anchors with different action counts',discovered.filter(c=>c.actionDeltas.length).length)
  if(report)writeFileSync(report,JSON.stringify({...matrix,summary,unprobed,results},null,2)+'\n')
  // An explicit full-coverage gate must not pass because all *existing* probes passed.
  process.exitCode=results.some(r=>r.status==='unverified') ? 2 :
    results.some(r=>r.status==='difference') ? 1 :
    process.env.REQUIRE_ALL_ROUTES==='1' && (unprobed.length || matrix.checks.some(c=>c.status==='unmapped'))?2:0
}catch(e){console.error('UNVERIFIED',e.message);process.exitCode=2}
finally{rmSync(temp,{recursive:true,force:true})}
