import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'

function documentFixture(){
  const html=readFileSync(new URL('../entry/src/main/resources/rawfile/mcp-host.html',import.meta.url),'utf8')
  const context=new EventTarget()
  const sent=[],received=[]
  const frame={style:{},contentWindow:{},isConnected:true,setAttribute(){},remove(){this.isConnected=false}}
  const state={}
  const studio=new EventTarget()
  studio.start=()=>{}
  studio.close=()=>{}
  studio.postMessage=value=>sent.push(JSON.parse(value))
  const channel={postMessage:value=>received.push(value.message),close(){}}
  const send=(target,source,data,ports=[])=>{
    const event=new Event('message')
    Object.assign(event,{data,source,ports})
    target.dispatchEvent(event)
  }
  const renderer=vm.createContext({window:context,setTimeout,clearTimeout,document:{
    createElement:()=>frame,querySelector:()=>state,body:{appendChild(){}}
  }})
  vm.runInContext(html.split('<script>')[1].split('</script>')[0],renderer)
  send(context,null,'pocket-resources',[studio])
  renderer.mountDocument('<p>fixture</p>','proof-test')
  const verify=proof=>send(context,frame.contentWindow,{t3:'t3-mcp-app-document',proof},[channel])
  const request=(method='resources/read',source=frame.contentWindow)=>send(context,source,{
    jsonrpc:'2.0',id:33,method,params:{uri:'ui://fixture/file',threadId:'other',itemId:'another'}
  })
  return {verify,request,sent,received,close:()=>context.dispatchEvent(new Event('pagehide')),
    answer:()=>send(studio,null,JSON.stringify({seq:1,data:{contents:[]}}))}
}

test('resource reads are document-scoped and carry no frame-supplied session or thread fields',()=>{
  const app=documentFixture()
  app.verify('wrong')
  app.request()
  assert.equal(app.sent.length,0)
  app.verify('proof-test')
  app.request('resources/read',{})
  app.request('tools/call')
  assert.equal(app.received[0].error.code,-32601)
  assert.equal(app.sent.length,0)
  app.request()
  assert.deepEqual(app.sent,[{seq:1,uri:'ui://fixture/file'}])
  app.answer()
  assert.equal(app.received.at(-1).id,33)
  assert.equal(app.received.at(-1).result.contents.length,0)
  app.close()
})
test('closing the tool cancels outstanding resource responses and removes the dispatcher',()=>{
  const app=documentFixture()
  app.verify('proof-test')
  for (let i=0;i<6;i++) app.request()
  assert.equal(app.sent.length,4)
  const before=app.received.length
  app.close()
  app.answer()
  app.request()
  assert.equal(app.received.length,before)
  assert.equal(app.sent.length,4)
})
