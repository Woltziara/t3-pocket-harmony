import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { pairing } from '../entry/src/main/ets/Wire.ts'
import { endpointOrigin } from '../entry/src/main/ets/SettingsAccess.ts'

const read=name=>readFileSync('entry/src/main/ets/pages/'+name,'utf8')
const source=read('PairInput.ts').replace(/^import .*$/gm,'').replace(/^export /gm,'')
const input=Function('pairing','endpointOrigin',stripTypeScriptTypes(source)+'\nreturn {pairFields,directPair,editPair,pairOrigin}')(pairing,endpointOrigin)
const {pairFields,directPair,editPair,pairOrigin}=input
const host='https://isolated.fixture.invalid'
const link=host+'/pair#token=fake%2B%26%25'

test('direct cpolar input round-trips the code exactly once in the shared protocol',()=>{
  for (const address of [host,host+'/',host.slice(8),host.toUpperCase(),host+':443']) {
    for(const code of ['example','fake+&%','fake%2B','孤立样例','/x=','?a#b']) {
      const built=directPair(address,' '+code+' ')
      assert.deepEqual(pairing(built),{origin:host,code})
    }
  }
  assert.equal(pairOrigin(host+':8443'),host+':8443')
  assert.deepEqual(pairFields(link),{address:host,code:'fake+&%'})
  assert.equal(directPair(host,'fake+&%'),link)
})

test('pasting either field replaces both, editing a verified endpoint drops its previous code',()=>{
  for(const codeField of [true,false]) {
    const result=editPair('https://prior.fixture.invalid','previous',link,codeField)
    assert.deepEqual(result,{address:host,code:'fake+&%'})
    assert.equal(editPair(result.address,result.code,host+'/path',false).code,'')
    assert.equal(editPair(result.address,result.code,host+'/',false).code,'fake+&%')
    assert.equal(editPair(result.address,result.code,'https://other.fixture.invalid',false).code,'')
    assert.equal(editPair(result.address,result.code,'replacement',true).address,host)
  }
})

test('invalid addresses, broken QR links and nested links never form a login attempt',()=>{
  for (const bad of ['http://unpaired.invalid',host+'?url=another',host+'#secret',host+'/folder',
      'https://account@host',host+':0',host+':65536','bad name','https://a..b','https://-a','https://x\\y']) {
    assert.equal(directPair(bad,'fake'),'')
    assert.equal(pairFields(bad+'/pair#token=fake'),undefined)
  }
  for (const bad of ['','invalid code',link,'\u0000','\ud800']) assert.equal(directPair(host,bad),'')
  for(const invalid of [host+'/pair#token=%ZZ',host+'/pair#token=%00','t3-thread://v1/message','bad']) {
    assert.equal(pairFields(invalid),undefined)
  }
})

function actions(scanner) {
  const view=read('PairWelcome.ets')
  const methods=view.slice(view.indexOf('  update('),view.indexOf('  build()'))
  const body=stripTypeScriptTypes('class Form {\n'+methods+'\n}')
  const factory=Function('scanBarcode','pairFields','directPair','editPair',body+'\nreturn new Form()')
  const form=factory({startScanForResult:scanner},pairFields,directPair,editPair)
  return Object.assign(form,{address:host,code:'draft',getUIContext:()=>({
    getHostContext:()=>({}),getFocusController:()=>({clearFocus(){}})
  }),onEdit(){this.error=''},onSubmitLink(value){this.sent=value}})
}

test('scan never submits, leaves previous input on cancellation, rejects stale results and guards duplicate scans', async()=>{
  for(const scenario of ['qr','cancel','invalid','unmount']) {
    let finish,calls=0
    const form=actions(()=>{calls++;return new Promise((resolve,reject)=>{
      finish=()=>scenario==='cancel'?reject(new Error('local fixture')):resolve({originalValue:scenario==='invalid'?'invalid':link})
    })})
    const first=form.scan()
    await form.scan()
    form.submit()
    assert.equal(calls,1)
    assert.equal(form.sent,undefined)
    form.disposed=scenario==='unmount'
    finish()
    await first
    assert.equal(form.sent,undefined)
    assert.equal(form.code,scenario==='qr'?'fake+&%':'draft')
    if (scenario==='qr') {
      form.busy=true
      form.submit()
      assert.equal(form.sent,undefined)
      form.busy=false
      form.submit()
      assert.equal(form.sent,link)
    } else if (scenario!=='unmount') {
      assert.ok(form.scanError)
      form.update('edited',true)
      assert.equal(form.scanError,'')
      assert.equal(form.code,'edited')
    }
  }
})

if(process.env.TASK_ANDROID_SOURCE) {
  test('HTTPS cpolar destinations and codes agree with the frozen Android pairing builder',()=>{
    const file=process.env.TASK_ANDROID_SOURCE+'/apps/mobile/src/features/connection/pairing.ts'
    const original=readFileSync(file,'utf8')
    const begin=original.indexOf('function isIpLiteral(')
    const end=original.indexOf('export class ',begin)
    const build=original.indexOf('export function buildPairingUrl(')
    const parse=original.indexOf('export function parsePairingUrl(',build)
    assert.ok(begin>=0 && end>begin && build>end && parse>build)
    const code=original.slice(begin,end)+original.slice(build,parse).replace('export function','function')
    const android=Function(stripTypeScriptTypes(code)+'\nreturn buildPairingUrl')()
    for(const address of [host,host.slice(8),host+':9443',host.toUpperCase()+'/']) {
      for(const token of ['fake+&%','fake%2B','fixture','样例=','a/b']) {
        const url=new URL(android(address,token))
        const target=pairing(directPair(address,token))
        assert.equal(url.origin,target.origin)
        assert.equal(new URLSearchParams(url.hash.slice(1)).get('token'),target.code)
      }
    }
  })
}

test('the actual pairing controller serializes retries and keeps thread-link routing ahead of settings',async()=>{
  const source=read('Index.ets')
  const begin=source.indexOf('  async pair():')
  const end=source.indexOf('  async disconnect()',begin)
  assert.ok(begin>0 && end>begin)
  const body=stripTypeScriptTypes('class Entry {\n'+source.slice(begin,end)+'\n}')
  assert.match(source,/PairWelcome\(\{adding:this.linkFromStudios/)
  for(const mode of ['first','settings','deep','picker','failure']) {
    let calls=0
    const login=async(target)=>{
      calls++
      assert.equal(target.origin,host)
      await Promise.resolve()
      if(mode==='failure')throw new Error('invalid fixture')
      return {origin:host,workspaceKey:'target',environmentId:'fixture'}
    }
    const execute=Function('pairing','login',body+'\nreturn Entry.prototype.pair')(pairing,login)
    const old={origin:'https://old.fixture.invalid',workspaceKey:'old'}
    const page={link,screen:'pair',session:old,updatingPair:mode!=='first',linkFromStudios:mode==='picker',
      settingsPage:mode==='first'||mode==='picker'?'':'environments',deepIntent:mode==='deep'?'t3-thread://v1/demo':'',
      async rememberStudio(s){this.saved=s},enter(s){this.session=s;this.screen='desk';this.settingsPage='';this.linkFromStudios=false}}
    await Promise.all([execute.call(page),execute.call(page)])
    assert.equal(page.busyAuth,false)
    assert.equal(calls,1)
    assert.equal(page.screen,mode==='failure'?'pair':mode==='settings'?'settings':'desk')
    if(mode==='failure') {
      assert.equal(page.session,old)
      assert.ok(page.authError)
      assert.equal(page.saved,undefined)
    } else {
      assert.equal(page.saved,page.session)
      assert.equal(!!page.taskPicker,mode==='picker')
    }
    assert.equal(page.link,'')
    if (mode==='deep') assert.equal(page.deepIntent,'t3-thread://v1/demo')
  }
})
