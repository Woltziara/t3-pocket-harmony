import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'

function documentFixture(enabled=true,alive=true){
  const html=readFileSync(new URL('../entry/src/main/resources/rawfile/mcp-host.html',import.meta.url),'utf8')
  const context=new EventTarget()
  const sent=[],received=[]
  const frame={style:{},contentWindow:{},isConnected:true,setAttribute(){},remove(){this.isConnected=false}}
  const state={}
  const studio=new EventTarget()
  studio.start=()=>{}
  studio.close=()=>{}
  studio.postMessage=value=>{ if(value!=='closed') sent.push(JSON.parse(value)) }
  const probes=[]
  const channel={postMessage:value=>{
    if (value.alive) {
      probes.push(value.alive)
      if (alive) channel.onmessage({data:{alive:value.alive}})
    } else received.push(value.message)
  },close(){}}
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
  renderer.mountDocument('<p>fixture</p>','proof-test',enabled)
  const verify=proof=>send(context,frame.contentWindow,{t3:'t3-mcp-app-document',proof},[channel])
  const request=(method='resources/read',source=frame.contentWindow,params={uri:'ui://fixture/file',threadId:'other',itemId:'another'})=>send(context,source,{
    jsonrpc:'2.0',id:33,method,params
  })
  return {verify,request,sent,received,channel,probes,close:()=>context.dispatchEvent(new Event('pagehide')),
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
  assert.equal(app.received[0].error.code,-32602)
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

test('the verified original document must confirm each probe before native dispatch',()=>{
  const app=documentFixture(true,false)
  app.verify('proof-test')
  app.request('tools/call',undefined,{name:'edit',arguments:{a:1},threadId:'other',readOnly:true})
  assert.equal(app.sent.length,0)
  app.channel.onmessage({data:{alive:99}})
  assert.equal(app.sent.length,0)
  app.channel.onmessage({data:{alive:1}})
  app.channel.onmessage({data:{alive:1}})
  assert.deepEqual(app.sent,[{seq:1,method:'tools/call',name:'edit',arguments:{a:1}}])
  app.request('ui/update-model-context',undefined,{conversationThreadId:'other',structuredContent:{a:true}})
  app.channel.onmessage({data:{alive:2}})
  assert.deepEqual(app.sent.at(-1),{seq:2,method:'ui/update-model-context',structuredContent:{a:true}})
  app.channel.onmessage({data:{closed:true}})
  app.request()
  assert.equal(app.sent.length,2)
})
test('ungranted views and invalid arguments never dispatch',()=>{
  const locked=documentFixture(false)
  locked.verify('proof-test')
  locked.request('tools/call',undefined,{name:'foo'})
  assert.equal(locked.received[0].error.code,-32601)
  locked.close()
  const app=documentFixture()
  app.verify('proof-test')
  app.request('tools/call',undefined,{name:'foo',arguments:[]})
  app.request('ui/update-model-context',undefined,{structuredContent:[]})
  app.request('ui/update-model-context',undefined,{content:'oops'})
  app.request('resources/read',undefined,{uri:'  '})
  assert.equal(app.sent.length,0)
  assert.equal(app.received.filter(r=>r.error.code===-32602).length,4)
  app.close()
})

const {documentRequest}=await import('../entry/src/main/ets/pages/McpRequest.ts')
function fixture({callable=true,readOnly=false,allow=true}={}){
  const calls=[],dialogs=[]
  const host={
    threadId:'source',conversationThreadId:'current',itemId:'original',current:()=>true,
    confirm:async(...args)=>{dialogs.push(args);return allow},
    send:async(method,body)=>{
      calls.push([method,body])
      if (method==='mcpApps.toolInfo') return {callable,readOnly}
      if (method==='mcpApps.callTool') return {content:[{type:'text',text:'ok'},{type:'image'}],isError:true,_meta:null}
      return {}
    }
  }
  const request=event=>documentRequest(host,{seq:5,threadId:'bad',itemId:'bad',conversationThreadId:'bad',...event})
  return {host,calls,dialogs,request}
}
const tool={method:'tools/call',name:'edit',arguments:{a:1}}
const update={method:'ui/update-model-context',content:[{type:'text',text:'abc'}],structuredContent:{key:true}}

test('permission comes from Studio and only a callable read-only tool skips confirmation',async()=>{
  for (const [callable,readOnly,allow,expected,prompts] of [
    [false,true,true,1,0],[true,true,false,2,0],[true,false,false,1,1],[true,false,true,2,1]
  ]) {
    const app=fixture({callable,readOnly,allow})
    const result=await app.request({...tool,readOnly:true})
    assert.deepEqual(app.calls[0],['mcpApps.toolInfo',{threadId:'source',itemId:'original',name:'edit'}])
    assert.equal(app.dialogs.length,prompts)
    assert.equal(app.calls.length,expected)
    if (expected===2) {
      assert.deepEqual(app.calls[1],['mcpApps.callTool',{threadId:'source',itemId:'original',name:'edit',arguments:{a:1}}])
      assert.deepEqual(result.data,{content:[{type:'text',text:'ok'}],isError:true})
    } else assert.ok(result.error)
  }
})
test('model context replacement and clearing require consent and use the current conversation',async()=>{
  for (const event of [update,{method:update.method}]) {
    const app=fixture()
    assert.deepEqual((await app.request(event)).data,{})
    const {method,...body}=event
    assert.deepEqual(app.calls,[['mcpApps.updateModelContext',{threadId:'source',itemId:'original',conversationThreadId:'current',...body}]])
    const refused=fixture({allow:false})
    assert.ok((await refused.request(event)).error)
    assert.equal(refused.calls.length,0)
  }
})
test('closing at metadata or consent boundaries aborts writes and failures are redacted',async()=>{
  const app=fixture()
  app.host.send=async()=>{app.host.current=()=>false;return {callable:true,readOnly:true}}
  assert.ok((await app.request(tool)).error)
  for (const event of [tool,update]) {
    const old=fixture()
    old.host.confirm=async()=>{old.host.current=()=>false;return true}
    assert.ok((await old.request(event)).error)
    assert.equal(old.calls.length,event===tool?1:0)
    const failed=fixture()
    failed.host.send=async()=>{throw new Error('private')}
    assert.doesNotMatch((await failed.request(event)).error,/private/)
  }
})
