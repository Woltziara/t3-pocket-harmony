import {join} from 'node:path'
import {readFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {isDeepStrictEqual} from 'node:util'
try {
  const [upstream,root='.']=process.argv.slice(2)
  const folder='apps/mobile/src/features/terminal/'
  const source=name=>execFileSync('git',['-C',upstream,'show','18152825ca2c992d550a70f1820138b0bb88add2:'+folder+name],{encoding:'utf8'})
  const screen=source('ThreadTerminalRouteScreen.tsx')
  const prefs=source('terminalPreferences.ts')
  const harmony=readFileSync(join(root,'entry/src/main/ets/pages/Terminal.ets'),'utf8')
  const keys=[...screen.matchAll(/\{ kind: "send", key: "([^"]+)", label: "([^"]+)", data: ("(?:\\.|[^"])*") \}/g)]
  if(!keys.length||keys.length!==screen.split('{ kind: "send", key:').length-1)throw Error('toolbar parser')
  const expected=keys.map(([,key,label,data])=>[label,JSON.parse(data)])
  const actual=[...harmony.matchAll(/Button\('([^']+)'\).*?this\.write\('([^']*)',false\)/g)].map(([,label,data])=>[label.toLowerCase(),JSON.parse('"'+data+'"')])
  // New candidates supply the same entries as a typed array driving ForEach.
  if(harmony.includes('this.shortcuts')){
    const rows=[...harmony.matchAll(/\{label:'([^']+)',data:'([^']+)'\}/g)]
    if(!rows.length||!harmony.includes('this.sendKey(key.data)'))throw Error('keyboard not connected')
    actual.push(...rows.map(([,label,data])=>[label.toLowerCase(),JSON.parse('"'+data+'"')]))
  }
  let failed=0
  function check(label,a,h){
    if(!isDeepStrictEqual(a,h)){failed++; console.log('DIFF',label,JSON.stringify(a),JSON.stringify(h))}
  }
  for(const [label,data] of expected)check('key '+label,data,actual.find(x=>x[0]===label)?.[1])
  for(const key of ['DEFAULT_TERMINAL_FONT_SIZE','TERMINAL_FONT_SIZE_STEP','MIN_TERMINAL_FONT_SIZE','MAX_TERMINAL_FONT_SIZE']){
    const pattern=new RegExp('const '+key+'\\s*(?::\\s*number\\s*)?=\\s*([\\d.]+)')
    const a=prefs.match(pattern)
    if(!a) throw Error(key)
    check(key,Number(a[1]),harmony.match(pattern)?.[1] ? Number(harmony.match(pattern)[1]):null)
  }
  check('clear',screen.includes('terminalEnvironment.clear'),harmony.includes("'terminal.clear'"))
  if(!failed)console.log('PASS terminal',keys.length,'send keys, font range, clear binding')
  process.exitCode=failed?1:0
}catch(e){console.error('UNVERIFIED',e.message);process.exitCode=2}
