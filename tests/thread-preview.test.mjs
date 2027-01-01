import {test} from 'node:test'
import assert from 'node:assert/strict'
import {stripTypeScriptTypes} from 'node:module'
import {readFileSync} from 'node:fs'
import * as api from '../entry/src/main/ets/pages/PreviewProtocol.ts'
import {staticDocument} from '../entry/src/main/ets/BookPreview.ts'

const thread='fixture-1'
const origin='https://isolated.cpolar.example:443'
const tab={threadId:thread,tabId:'a',runtime:'server',navStatus:{title:'one',url:'https://studio.example/docs'},updatedAt:'2026-01-01T00:00:00Z'}
const tab2={...tab,tabId:'b',updatedAt:'2026-04-02T00:00:00Z'}
const source={servers:[{port:5173,url:'http://127.0.0.1:5173/home',terminal:{threadId:thread}}]}
const rows=api.viewerServers(source,thread)
const choice=api.viewerBrowserTabs({sessions:[tab]},thread)[0]

test('capabilities require a known environment and honor managed tunnel denial',()=>{
  const config={environment:{environmentId:'here',capabilities:{serverBrowser:true}},settings:{enableDeviceSupport:true,enablePreviewTunnel:true}}
  for(const mode of ['device','local','browser']) {
    assert.equal(api.supportsViewer(config,'here',mode),true)
    assert.equal(api.supportsViewer(config,'other',mode),false)
    assert.equal(api.supportsViewer({environment:{environmentId:'here'}},'here',mode),false)
  }
  config.managedPolicy={limits:{previewTunnel:false}}
  assert.equal(api.supportsViewer(config,'here','local'),false)
  assert.equal(api.supportsViewer(config,'here','unsupported'),false)
})
test('server tabs stay in the selected thread, preserve an explicit choice and fall back to the most recent tab',()=>{
  const tabs=api.viewerBrowserTabs({sessions:[tab,{...tab,threadId:'other',tabId:'foreign'},
    {...tab,runtime:'desktop',tabId:'local'},tab2]},thread)
  assert.deepEqual(tabs.map(t=>t.key),['a','b'])
  assert.equal(api.selectViewer(tabs,'a').key,'a')
  assert.equal(api.selectViewer(tabs,'removed').key,'b')
  assert.equal(api.selectViewer([],''),undefined)
})
test('device list filters by thread and distinguishes identical serials without using a returned host URL',()=>{
  const state={sessions:[{threadId:thread,hostId:'first',deviceId:'sim-1',platform:'android'},
    {threadId:thread,hostId:'second',deviceId:'sim-1',platform:'android'},
    {threadId:'other',hostId:'third',deviceId:'sim-1',platform:'ios'}],devices:[{hostId:'first',id:'sim-1',name:'pixel'}],
    hosts:[{id:'first',label:'alpha',kind:'local'},{id:'second',label:'beta',kind:'ssh'}],hubBasePath:'/api/device-hub'}
  const views=api.viewerDevices(state,thread)
  assert.equal(views.length,2)
  assert.equal(views[0].title,'pixel · alpha')
  assert.notEqual(views[0].key,views[1].key)
  assert.equal(api.selectViewer(views,views[1].key).hostId,'second')
  assert.equal(api.selectViewer(views.slice(0,1),views[1].key).hostId,'first')
  assert.throws(()=>api.viewerDevices({...state,hubBasePath:'https://elsewhere.invalid/api/device-hub'},thread))
  assert.match(api.viewerEndpoint(origin,thread,views[1],'local-fixture'),/\/api\/screenshot\?device=sim-1&hostId=second&wsTicket=local-fixture$/)
})
test('tickets are escaped once, only sent to the paired HTTPS host and never copied into a local GET',()=>{
  for(const url of ['http://host','file:///path','https://host/prefix','https://one@two','https://host/#other','wss://host','https://host?x=3','https://host\\root']) {
    assert.throws(()=>api.viewerEndpoint(url,thread,choice,'ticket'))
  }
  const uri=new URL(api.viewerEndpoint(origin,'thread ?#&',{...choice,tabId:'a&b'},'fixture+#/?'))
  assert.equal(uri.protocol,'wss:')
  assert.equal(uri.hostname,'isolated.cpolar.example')
  assert.equal(uri.pathname,'/api/preview-stream/ws')
  assert.equal(uri.searchParams.get('threadId'),'thread ?#&')
  assert.equal(uri.searchParams.get('tabId'),'a&b')
  assert.equal(uri.searchParams.get('wsTicket'),'fixture+#/?')
  const page=api.loopbackLink('http://0.0.0.0:5173/list?x=2#section')
  assert.equal(page.url,'http://localhost:5173/list?x=2#section')
  assert.equal(new URL(api.studioTunnel(origin,page,rows,'fixture')).pathname,'/api/preview/tunnel')
  assert.equal(api.readPreviewPage(page).split('\r\n')[0],'GET /list?x=2 HTTP/1.1')
  assert.doesNotMatch(api.readPreviewPage(page),/ticket|authorization|cookie|fixture|cpolar/i)
  assert.throws(()=>api.studioTunnel(origin,{...page,port:5174},rows,'fixture'))
  assert.deepEqual(api.viewerServers({servers:[{...source.servers[0],terminal:{threadId:'other'}}]},thread),[])
})
test('untrusted links, browser credentials, redirects and incomplete local pages fail before rendering',()=>{
  assert.equal(api.loopbackLink('https://localhost:5173').url,'https://localhost:5173/')
  assert.equal(api.loopbackLink('https://127.0.0.1?q=1#nav').url,'https://localhost:443/?q=1#nav')
  for(const url of ['https://localhost@other.invalid','javascript:x','http://localhost:0','http://localhost:65536',
    'http://localhost:80/ok%0aheader','http://localhost:80//other','http://localhost@host:80',
    'http://localhost.invalid:5173','localhost:80/a\r\nX: 1','localhost:80/../\x00','http://10.0.0.1:80']) {
    assert.equal(api.loopbackLink(url),undefined,url)
  }
  for (const url of ['javascript:alert(1)','file:///private','https://user@site','data:text/html,a','http://host:99999/','ftp://example']) {
    assert.equal(api.remoteAddress(url),'')
  }
  const ok='HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n'
  assert.equal(api.previewBody(ok+'Transfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2\r\nde\r\n0\r\n\r\n'),'abcde')
  for(const value of [ok.replace('200','302')+'\r\nhtml',ok.replace('text/html','image/png')+'\r\nPNG',
    ok+'Content-Length: 99\r\n\r\nabc',ok+'Transfer-Encoding: chunked\r\n\r\n9\r\nabc',ok+'\r\n'+'x'.repeat(1024*1024)]) {
    assert.throws(()=>api.previewBody(value))
  }
})
test('stream ignores invalid controls and converts taps inside the rendered rectangle to CSS pixels',()=>{
  const op={type:'control',controller:'you',canOperate:true,generation:1}
  assert.deepEqual(api.viewerControl(JSON.stringify(op)),op)
  for(const raw of ['{}','{','null',JSON.stringify({...op,generation:null}),JSON.stringify({...op,controller:'owner'}),
    JSON.stringify({type:'viewport',width:-1,height:300}),JSON.stringify({type:'viewport',width:300,height:1e9})]){
    assert.equal(api.viewerControl(raw),undefined)
  }
  assert.deepEqual(api.viewerPointer(0,0,200,200,1000,600),[])
  assert.deepEqual(api.viewerPointer(0,0,200,200,0,600),[])
  assert.deepEqual(api.viewerPointer(100,100,200,200,1000,600).map(e=>[e.action,e.x,e.y]),[['down',500,300],['up',500,300]])
})

function harness() {
  const source=readFileSync('entry/src/main/ets/pages/ThreadPreviewTransport.ets','utf-8').split('\nconst maxFrame=')[1]
  const fakeSockets=[],requests=[],pending=[],received=[],errors=[],timers=new Map()
  const channel=()=> {
    const handlers={}
    const socket={on(tag,callback){handlers[tag]=callback},emit(tag,...args){handlers[tag]?.(...args)},
      async connect(uri){socket.url=uri;socket.emit('open');return true},
      async send(payload){requests.push(payload);return true},async close(){socket.closed=true}}
    fakeSockets.push(socket)
    return socket
  }
  const image={createImageSource(data){return {getImageInfo:async()=>({size:{width:32,height:32}}),createPixelMap:async()=>({data,release:async()=>{}}),release:async()=>{}}}}
  const util={TextEncoder:{create:()=>({encodeInto:s=>new TextEncoder().encode(s)})},
    TextDecoder:{create:()=>({decodeToString:b=>new TextDecoder().decode(b)})}}
  const deps={...api,image,util,staticDocument,webSocket:{createWebSocket:channel},http:{createHttp:()=>assert.fail('real network forbidden')},
    setTimeout:(callback,ms)=>{timers.set(ms,callback);return ms},clearTimeout:key=>timers.delete(key),
    previewTicket:async()=>new Promise(resolve=>pending.push(resolve))}
  const body=stripTypeScriptTypes('const maxFrame='+source.replace('export class','class'))
  const Channel=Function(...Object.keys(deps),body+'\nreturn PreviewTransport')(...Object.values(deps))
  const events={frame:value=>received.push(value),content:items=>received.push(items),text:raw=>received.push(raw),failed:value=>errors.push(value)}
  return {channel:new Channel({origin},thread,events),fakeSockets,requests,pending,received,errors,timers}
}
test('real transport discards late tickets, acknowledges empty timing frames, forwards one frame, releases on close',async()=>{
  const stale=harness()
  const connecting=stale.channel.connect(choice)
  stale.channel.close()
  stale.pending.shift()('fake')
  await connecting
  assert.equal(stale.fakeSockets.length,0)
  const ctx=harness()
  const start=ctx.channel.connect(choice)
  ctx.pending.shift()('fake')
  await start
  const ws=ctx.fakeSockets[0]
  ws.emit('message',null,new ArrayBuffer(0))
  ws.emit('message',null,new Uint8Array([1,2,3]).buffer)
  await new Promise(setImmediate)
  assert.equal(ctx.received.length,1)
  assert.deepEqual(ctx.requests.map(x=>JSON.parse(x).type),['ack','ack'])
  ws.emit('close')
  ws.emit('error')
  ws.emit('message',null,new ArrayBuffer(32))
  assert.equal(ctx.received.length,1)
  assert.equal(ctx.timers.size,0)
  assert.equal(ctx.errors.length,1)
  assert.doesNotMatch(ctx.errors.join(''),/fake|ticket/)
})
test('actual tunnel opens once, receives fragmented HTTP bytes and displays only native, inert page text',async()=>{
  const ctx=harness()
  const url=api.loopbackLink('http://localhost:5173/home')
  const stream=ctx.channel.openLocal(url,rows)
  ctx.pending.shift()('fixture')
  await stream
  const ws=ctx.fakeSockets[0]
  ws.emit('open')
  assert.deepEqual(ctx.requests.map(request=>new TextDecoder().decode(request)),[api.readPreviewPage(url)])
  const response='HTTP/1.1 200 OK\r\nContent-Type: text/html\r\n\r\n<h1>测试</h1><script>fetch("https://invalid")</script>'
  const bytes=new TextEncoder().encode(response)
  for (let pos=0;pos<bytes.length;pos+=3) ws.emit('message',null,bytes.slice(pos,pos+3).buffer)
  ws.emit('close')
  assert.deepEqual(ctx.received,[[{kind:'title',text:'测试'}]])
  assert.equal(ctx.errors.length,0)
  assert.equal(ctx.timers.size,0)
})

test('actual viewer rejects a late list after exit, silently closes an empty active list and preserves selection across reordering',async()=>{
  const source=readFileSync('entry/src/main/ets/pages/ThreadPreview.ets','utf8')
  const methods=['readTabs','update','chosen','choose','ownsControl','send','openPage'].map(name=>{
    const piece=source.match(new RegExp('^  (?:async )?'+name+'\\([\\s\\S]*?^  \\}','m'))?.[0]
    assert.ok(piece,name)
    return piece
  })
  const queue=[]
  const deps={...api,studioRead:async()=>new Promise(resolve=>queue.push(resolve))}
  const controller=Function(...Object.keys(deps),stripTypeScriptTypes('class TestPage {\n'+methods.join('\n')+'\n}')+'\nreturn TestPage')(...Object.values(deps))
  const page=Object.assign(new controller(),{threadId:thread,listRequest:0,generation:0,mode:'browser',current:'',rows:[],
    hasContent:false,started:[],stopViewer(){this.channel=undefined},startViewer(row){this.channel={};this.started.push(row.tabId)},
    exit(){this.closed=true},listSoon(ms){this.next=ms},failList(){throw new Error('isolated list failed')}})
  for(const mode of ['browser','device','local']){
    const fresh=Object.assign(new controller(),{mode,exit(){this.exited=true},stopViewer(){this.stopped=true}})
    fresh.update([])
    if(mode==='local') {
      assert.equal(fresh.exited,undefined)
      assert.equal(fresh.stopped,true)
    } else assert.equal(fresh.exited,true)
  }
  const first=page.readTabs()
  const second=page.readTabs()
  queue[1]({sessions:[tab,tab2]})
  await second
  queue[0]({sessions:[]})
  await first
  assert.equal(page.closed,undefined)
  assert.equal(page.chosen().key,'b')
  page.update(api.viewerBrowserTabs({sessions:[tab2,tab]},thread))
  assert.deepEqual(page.started,['b'])
  page.update(api.viewerBrowserTabs({sessions:[tab]},thread))
  assert.deepEqual(page.started,['b','a'])
  page.update([])
  assert.equal(page.closed,true)
  page.channel={send(){assert.fail('viewer without control attempted a write')}}
  page.live=true
  page.interactive=true
  page.control='another-viewer'
  page.send({type:'reload'})
  page.control='you'
  page.channel={send(value){page.sent=value}}
  page.send({type:'history',delta:-1})
  assert.equal(page.next,300)
  assert.deepEqual(page.sent,{type:'history',delta:-1})
})

test('a dropped stream fails once and a subsequent channel obtains its own ticket and listener',async()=>{
  const first=harness()
  const original=first.channel.connect(choice)
  first.pending.shift()('old-fixture')
  await original
  const originalSocket=first.fakeSockets[0]
  originalSocket.emit('error')
  originalSocket.emit('close')
  originalSocket.emit('message',null,'late control')
  assert.equal(first.errors.length,1)
  assert.equal(first.received.length,0)
  const replacement=harness()
  const restored=replacement.channel.connect(choice)
  replacement.pending.shift()('replacement-fixture')
  await restored
  const fresh=replacement.fakeSockets[0]
  assert.notEqual(fresh.url,originalSocket.url)
  fresh.emit('message',null,new Uint8Array([4,5]).buffer)
  await new Promise(setImmediate)
  assert.equal(replacement.received.length,1)
  replacement.channel.close()
  assert.equal(fresh.closed,true)
})

test('downloads bind to the current tab and thread and ignore any event URL',()=>{
  const info={type:'download',id:'file&tabId=b',fileName:'../a.csv',sizeBytes:3,url:'https://other.invalid'}
  const got=api.previewDownloadNotice(JSON.stringify(info))
  assert.equal(got.fileName,'_a.csv')
  const link=new URL(api.previewDownloadPath('thread/a','b',got.id),origin)
  assert.equal(link.origin,new URL(origin).origin)
  assert.deepEqual([...link.searchParams],[['threadId','thread/a'],['tabId','b'],['id','file&tabId=b']])
  for(const value of [{id:''},{fileName:1},{sizeBytes:-1},{sizeBytes:1.1},{sizeBytes:1073741825},{type:'control'}]){
    assert.equal(api.previewDownloadNotice(JSON.stringify({...info,...value})),undefined)
  }
  assert.equal(api.viewerControl('{"type":"popup","tabId":"child"}').tabId,'child')
  assert.equal(api.viewerControl('{"type":"popup","tabId":""}'),undefined)
})
