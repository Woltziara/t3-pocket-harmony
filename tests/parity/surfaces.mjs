// Registration identity, executable anchors and per-journey source deltas.
// Action names, counts and unitless source values are leads, not proof of missing UI.
import {execFileSync} from 'node:child_process'
import {readFileSync,readdirSync,writeFileSync} from 'node:fs'
import {join,resolve,relative} from 'node:path'
import {createRequire} from 'node:module'
import assert from 'node:assert/strict'

const sdk=process.env.DEVECO_HOME || '/Applications/DevEco-Studio.app/Contents'
const ts=createRequire(import.meta.url)(join(sdk,'sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'))
const here=import.meta.dirname
const [up,root=join(here,'../..'),out]=process.argv.slice(2)
const base=join(root,'entry/src/main/ets')
const read=path=>readFileSync(path,'utf8')
const files=readdirSync(base,{recursive:true}).filter(f=>/\.(ets|ts)$/.test(f))
const cache=new Map()
function text(path){
  if(!cache.has(path))cache.set(path,read(path))
  return cache.get(path)
}
function bound(target){
  const [file,name]=target.split(':')
  const options=files.filter(f=>f===file||f.endsWith('/'+file)||relative(root,join(base,f))===file)
  if(options.length!==1)throw Error('file '+target)
  const path=join(base,options[0])
  const s=text(path)
  const pattern=new RegExp('^(  |)(?:export )?(?:private |public )?(?:async )?(?:function )?'+name+'\\s*\\(','gm')
  const hits=[...s.matchAll(pattern)]
  if(!hits.length){
    const rows=s.split('\n').filter(row=>row.includes("new SettingsEntry('"+name+"',"))
    if(rows.length===1)return rows[0]
  }
  if(hits.length!==1)throw Error('builder '+target+' hits='+hits.length)
  const rest=s.slice(hits[0].index)
  const end=rest.search(new RegExp('^'+hits[0][1]+'\\}\\s*$','m'))
  if(end<0)throw Error('end '+target)
  return rest.slice(0,end+hits[0][1].length+1)
}
const seen=new Map()
function origin(ref){
  const [file,ln]=ref.split(':')
  if(!seen.has(file)){
    const src=text(join(up,file))
    const ast=ts.createSourceFile(file,src,ts.ScriptTarget.Latest,true)
    if(ast.parseDiagnostics.length)throw Error('parse '+file)
    seen.set(file,ast)
  }
  const ast=seen.get(file)
  const row=ast.text.split('\n')[Number(ln)-1]
  if(row===undefined)throw Error('source line '+ref)
  const pos=ast.getPositionOfLineAndCharacter(Number(ln)-1,row.search(/\S/)<0?0:row.search(/\S/))
  let node=ts.getTokenAtPosition(ast,pos)
  while(node && !ts.isFunctionDeclaration(node) && !ts.isArrowFunction(node) &&
    !ts.isFunctionExpression(node) && !ts.isMethodDeclaration(node) && !ts.isVariableStatement(node))node=node.parent
  if(!node)throw Error('no containing declaration '+ref)
  return node.getText()
}
function facts(s,android){
  const match=re=>[...s.matchAll(re)].map(m=>m[1])
  // UI inputs and event bindings are separate observations. Absence in an anchor
  // may mean the logic lives in a helper, not that an entire route is absent.
  const events=match(android?/\b(onPress|onLongPress|onChangeText|onSubmitEditing|onValueChange|onRefresh|onSelect|onConfirm|onCancel)\s*(?:=|:)/g:
    /\.(onClick|onChange|onSubmit|onAction|onTouch|onSelect|bindMenu|bindContextMenu|onRefresh)\s*\(/g)
  const actions=events.map(name=>{
    const action={onPress:'press',onClick:'press',onChangeText:'change',onValueChange:'change',onChange:'change',
      onSubmitEditing:'submit',onSubmit:'submit',onSelect:'select',onRefresh:'refresh'}
    return action[name]??name
  })
  const labels=match(android?/\b(?:accessibilityLabel|testID|placeholder)\s*[=:]\s*\{?["']([^"'\n]+)["']/g:
    /\.(?:accessibilityText|id)\(['"]([^"'\n]+)['"]\)/g)
  const limits=match(android?/\b(?:maxLength|numberOfLines|maxWidth|maxHeight|lineHeight|fontSize|borderRadius)\s*[:=]\s*\{?(\d+(?:\.\d+)?%?)/g:
    /\.(?:maxLength|maxLines|width|height|fontSize|borderRadius|lineHeight)\(['"]?(\d+(?:\.\d+)?%?)/g)
  const scopes=match(/['"]([a-z-]+:(?:read|write|operate|manage|admin|execute))['"]/g)
  return {actions,labels,limits,scopes}
}
const sorted=xs=>[...new Set(xs)].sort()
function compare(a,h){
  const diff=key=>sorted(a[key].filter(v=>!h[key].includes(v)))
  const events=sorted([...a.actions,...h.actions])
  const count=(names,event)=>names.filter(x=>x===event).length
  const countPair=event=>[count(a.actions,event),count(h.actions,event)]

  return {events:[a.actions.length,h.actions.length],eventCounts:Object.fromEntries(events.map(k=>[k,countPair(k)])),androidOnlyScopes:diff('scopes'),
    androidOnlyLabels:diff('labels'),numericLiterals:[sorted(a.limits),sorted(h.limits)]}
}
function run(){
  const git=(...args)=>execFileSync('git',['-C',up,...args],{encoding:'utf8'}).trim()
  const revision=git('rev-parse','HEAD')
  assert.equal(revision,'18152825ca2c992d550a70f1820138b0bb88add2')
  assert.equal(git('status','--porcelain','--','apps/mobile/src','apps/mobile-nitro/src','packages/shared/src','packages/client-runtime/src'),'')
  const stack=read(join(up,'apps/mobile/src/Stack.tsx'))
  const screens=[...stack.matchAll(/^\s*(\w+): createNativeStackScreen\(\{([\s\S]*?)\bscreen: (\w+),/gm)]
  assert.equal(screens.length,stack.match(/createNativeStackScreen\(/g).length)
  const rows=read(join(here,'routes.tsv')).trim().split('\n').slice(1).map(x=>x.split('\t'))
  const lookup=new Map(rows.map(r=>[r[0],r]))
  assert.equal(lookup.size,rows.length)
  assert.equal(lookup.size,screens.length)
  const findings=[]
  const missing=[]
  const routed=new Set()
  for(const [,key,,component] of screens){
    assert.equal(lookup.get(key)?.[1],component,key)
    assert(!routed.has(key))
    routed.add(key)
    const row=lookup.get(key)
    if(['SettingsAuth','SettingsWaitlist'].includes(key)){
      findings.push({key,scope:'cpolar'})
      continue
    }
    if(key==='ComponentCatalog'){
      findings.push({key,scope:'development-only',status:'unmapped'})
      continue
    }
    for(const tag of row[4].split(' ')){
      const [table,index]=tag.split('#')
      const item=text(join(here,table)).split('\n')[Number(index)-1].split('\t')
      assert.equal(item[0],key,tag)
      const [,from,journey,to]=item
      const pair={key,from,to,journey}
      try{
        const android=origin(from), harmony=bound(to)
        findings.push({...pair,...compare(facts(android,true),facts(harmony,false)),status:'source-only'})
      }catch(e){
        missing.push(e.message)
        findings.push({...pair,status:'unverified',reason:e.message})
      }
    }
  }
  const data={revision,registered:screens.length,checks:findings}
  if(out)writeFileSync(out,JSON.stringify(data,null,2)+'\n')
  console.log('Routes',screens.length,'mapped pairs',findings.filter(x=>x.to).length,'unresolved anchors',missing.length)
  if(missing.length){console.error(sorted(missing).join('\n'));process.exitCode=2}
}
try{run()}catch(e){console.error('UNVERIFIED',e.message);process.exitCode=2}
