"""Build an isolated Bun fixture. Does not start the service or touch the product endpoints."""
import base64
from io import BytesIO
from pathlib import Path
import sys
import wave
from zipfile import ZipFile, ZIP_DEFLATED, ZIP_STORED

root=Path(__file__).resolve().parents[1]
local=root/'.local'
local.mkdir(exist_ok=True)
mock=(root/'tests/mock.ts').read_text()
def patch(before,after):
    global mock
    assert mock.count(before)==1,(before,mock.count(before))
    mock=mock.replace(before,after)

def blob(data):
    return "Buffer.from('"+base64.b64encode(data).decode()+"','base64')"

book=BytesIO()
with ZipFile(book,'w') as archive:
    archive.writestr('mimetype','application/epub+zip',compress_type=ZIP_STORED)
    archive.writestr('META-INF/container.xml','<container><rootfiles><rootfile full-path="OPS/fixture.opf"/></rootfiles></container>',compress_type=ZIP_DEFLATED)
    archive.writestr('OPS/fixture.opf','<package><manifest><item id="first" href="one.xhtml" media-type="application/xhtml+xml"/><item id="second" href="two.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="first"/><itemref idref="second"/></spine></package>',compress_type=ZIP_DEFLATED)
    archive.writestr('OPS/two.xhtml','<h2>QA second chapter</h2><p>Second body</p>',compress_type=ZIP_STORED)
    archive.writestr('OPS/one.xhtml','<h1>QA first chapter</h1><p>First body</p><script>hidden-script</script>',compress_type=ZIP_DEFLATED)
sound=BytesIO()
with wave.open(sound,'w') as out:
    out.setparams((1,2,16000,0,'NONE',''))
    out.writeframes(bytes(256000))
frame=blob((local/'md-fixture.png').read_bytes())
pdf=BytesIO()
pdf.write(b'%PDF-1.4\n')
offsets=[]
for i,part in enumerate(['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Count 1 /Kids [3 0 R] >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 160 100] /Contents 4 0 R >>',
    '<< /Length 23 >>\nstream\n0 0 80 60 re 0.5 g f\nendstream'],1):
    offsets.append(pdf.tell())
    pdf.write((str(i)+' 0 obj\n'+part+'\nendobj\n').encode())
index=pdf.tell()
pdf.write(b'xref\n0 5\n0000000000 65535 f \n')
for pos in offsets:pdf.write(f'{pos:010} 00000 n \n'.encode())
pdf.write(f'trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n{index}\n%%EOF\n'.encode())
body='<html><head><script>hidden-script</script></head><body><h1>QA HTML heading</h1><p>Safe fixture body</p><iframe src="https://blocked.invalid">External frame</iframe></body></html>'
prefix="""
const qaFiles=new Map<string,[string,Buffer]>([
  ['preview.html',['text/html',Buffer.from(%r)]],
  ['book.epub',['application/epub+zip',%s]],
  ['sample.pdf',['application/pdf',%s]],
  ['silent.wav',['audio/wav',%s]],
  ['invalid.epub',['application/epub+zip',Buffer.from('not a ZIP')]]
])
const frameFixture=%s
const viewers=new WeakMap()
let qaURL='https://fixture.invalid/new'
let qaSelected='new'
let qaGeneration=0
const nav=()=>['old','new'].map(id=>({threadId:a.id,tabId:id,runtime:'server',
  navStatus:{_tag:'Success',title:'QA '+id,url:id==='old'?'https://fixture.invalid/old':qaURL},
  canGoBack:true,canGoForward:true,updatedAt:id==='old'?'2026-01-01T00:00:00Z':'2026-04-01T00:00:00Z'}))
"""%(body,blob(book.getvalue()),blob(pdf.getvalue()),blob(sound.getvalue()),frame)
patch('const json=(obj:any)',prefix+'const json=(obj:any)')
patch(" if(p==='/api/pull-requests/diff'",r""" const u=new URL(req.url)
 if(p==='/api/auth/websocket-ticket/media')return json({ticket:'isolated-media'})
 if(p.startsWith('/api/assets/fixture/') && qaFiles.has(p.slice(20))){
   const [type,body]=qaFiles.get(p.slice(20))!
   return new Response(body,{headers:{'Content-Type':type,'Content-Length':String(body.length)}})
 }
 if(p==='/qa/reset-browser' && req.method==='POST'){
   qaURL='https://fixture.invalid/new'
   qaSelected='new'
   return json({reset:true})
 }
 if(u.searchParams.get('wsTicket')==='isolated-media'){
   if(p==='/api/preview-stream/download' && u.searchParams.get('threadId')===a.id &&
      u.searchParams.get('tabId')==='new' && u.searchParams.get('id')==='qa-download') {
     return new Response('QA123',{headers:{'Content-Type':'application/octet-stream','Content-Length':'5'}})
   }
   if(p==='/api/preview-stream/ws'&&u.searchParams.get('threadId')===a.id&&['old','new'].includes(u.searchParams.get('tabId')||'')){
     if(server.upgrade(req,{data:{type:'browse',tab:u.searchParams.get('tabId')}}))return
   }
   if(p==='/api/preview/tunnel'&&u.searchParams.get('port')==='5173'){
     if(server.upgrade(req,{data:{type:'tunnel'}}))return
   }
   if(['/api/device-hub/vendor/serve-emu/api/screenshot','/api/device-hub/vendor/serve-sim/api/screenshot'].includes(p)&&
      u.searchParams.get('device')==='demo-1' && ['qa-a','qa-b'].includes(u.searchParams.get('hostId')||'')){
     return new Response(frameFixture,{headers:{'Content-Type':'image/png'}})
   }
   return new Response('forbidden',{status:403})
 }
 if(p==='/api/pull-requests/diff'""")
patch("},websocket:{message(ws,msg){",r"""},websocket:{open(ws){
 const info=ws.data as {type?:string,tab?:string}|undefined
 if(info?.type==='browse'){
   const n=++qaGeneration
   ws.send(JSON.stringify({type:'control',canOperate:true,controller:'you',generation:n,dialog:null}))
   ws.send(JSON.stringify({type:'viewport',width:80,height:40}))
   ws.send(frameFixture)
   viewers.set(ws,JSON.stringify([info.tab,n]))
 }
},message(ws,msg){
 const info=ws.data as {type?:string,tab?:string}|undefined
 if(info?.type==='tunnel'){
   const input=Buffer.from(msg).toString('utf8')
   if(!input.startsWith('GET /')||!input.includes('\r\nHost: localhost:5173\r\n')||/authorization:|wsTicket=|cookie:/i.test(input)){
     ws.close(1008);return
   }
   const route=input.split(' ')[1]
   const js=route==='/qa.js'
   const body=js ? "document.getElementById('status').textContent='Tunnel script ready';document.title='QA script ready';" :
     route==='/next' ? '<html><title>QA next</title><body>QA tunnel next</body></html>' :
     '<html><head><title>Loopback fixture</title></head><body><h2>Loopback fixture</h2><p id="status">Native local body</p><a href="/next">QA next page</a><script src="/qa.js"></script></body></html>'
   const html=Buffer.from(body)
   ws.send(Buffer.from('HTTP/1.1 200 OK\r\nContent-Type: '+(js?'application/javascript':'text/html')+'; charset=utf-8\r\nContent-Length: '+html.length+'\r\nConnection: close\r\n\r\n'))
   ws.send(html)
   setTimeout(()=>ws.close(),150)
   return
 }
 if(info?.type==='browse'){
   const input=JSON.parse(msg.toString())
   if(input.type==='ack'||input.type==='mouse'||input.type==='wheel')return
   if(input.type==='history')qaURL='https://fixture.invalid/previous'
   if (input.type==='reload' && info.tab==='new' ) {
     ws.send(JSON.stringify({type:'download',id:'qa-download',fileName:'T3-Pocket-Test.csv',sizeBytes:5}))
   }
   if(input.type==='reload')qaURL='https://fixture.invalid/reloaded'
   if(input.type==='navigate')qaURL='https://fixture.invalid/entered'
   if(input.type==='releaseControl'||input.type==='takeControl'){
     ws.send(JSON.stringify({type:'control',canOperate:true,controller:input.type==='takeControl'?'you':'unclaimed',generation:++qaGeneration,dialog:null}))
   }
   for(const peer of qaObservers)peer.send(chunk({threadId:a.id,type:'navigated',tabId:info.tab}))
   ws.send(frameFixture)
   return
 }""")
patch('const qaFiles=', 'const qaObservers=new Set<any>()\nconst qaFiles=')
patch(" if(frame.tag==='server.getConfig'){",r""" if(frame.tag==='subscribeServerConfig' && c.usageLimitSources===true){
   ws.send(chunk({version:1,type:'usageLimitSourcesUpdated',payload:{sources:[{id:'hub',kind:'http',label:'Fixture source',
     checkedAt:now(),accounts:[],quotaAccounts:[{id:'sample',label:'codex',windows:[{id:'day',label:'Daily',usedPercent:38}]}]}]}}));return
 }
 if(frame.tag==='subscribeDeviceState'){
   ws.send(chunk({hubBasePath:'/api/device-hub',hosts:[{label:'Alpha',id:'qa-a',kind:'local'},{label:'Beta',id:'qa-b',kind:'ssh'}],
    sessions:[{threadId:a.id,hostId:'qa-a',platform:'ios',deviceId:'demo-1'},{threadId:a.id,hostId:'qa-b',platform:'android',deviceId:'demo-1'},
      {threadId:'unrelated',hostId:'qa-c',platform:'android',deviceId:'hidden'}],
    devices:[{hostId:'qa-a',id:'demo-1',name:'QA iOS'},{hostId:'qa-b',id:'demo-1',name:'QA Android'}]}));return
 }
 if(frame.tag==='subscribePreviewEvents'){qaObservers.add(ws);return}
 if(frame.tag==='preview.list'){
   if(c.threadId!==a.id){fail();return}
   ok({sessions:[...nav(),{...nav()[0],threadId:'other',tabId:'other'},{...nav()[0],runtime:'desktop',tabId:'desk'}],serverEpoch:'qa',revision:++qaGeneration});return
 }
 if(frame.tag==='subscribeDiscoveredLocalServers'){
   ws.send(chunk({servers:[{url:'http://127.0.0.1:5173/',host:'localhost',port:5173,terminal:{threadId:a.id}},{url:'http://foreign.invalid:1000',port:1000}]}));return
 }
 if(frame.tag==='server.getConfig'){""")
patch(" if(frame.tag==='server.getConfig'){\n  const config=settingsFixture.config({environment:", " if(frame.tag==='server.getConfig'){\n  const config=settingsFixture.config({settings:{enablePreviewTunnel:true,enableDeviceSupport:true},environment:")
patch("    pullRequests:true,issues:true,threadPullRequests:true,threadPullRequestWatch:true,threadStop:true","    serverBrowser:true,pullRequests:true,issues:true,threadPullRequests:true,threadPullRequestWatch:true,threadStop:true")
patch("   ok({entries:[{path:'src/fixture.txt',kind:'file'}],truncated:false});return","""   ok({entries:[{path:'src/fixture.txt',kind:'file'},...[...qaFiles.keys(),'anchor.md','jump.txt'].map(name=>({path:'src/'+name,kind:'file'}))],truncated:false});return""")
patch("  const asset=c.resource","""  const asset=c.resource
  if(asset?._tag==='draft-workspace-file' && asset.cwd==='/fixture/1' && asset.path.startsWith('src/') && qaFiles.has(asset.path.slice(4))){
     ok({relativeUrl:'/api/assets/fixture/'+asset.path.slice(4),expiresAt:Date.now()+60000});return
  }""")
patch("  const body=c.relativePath==='online.md'",r"""  const path=c.relativePath.slice(4)
  if(c.relativePath.startsWith('src/') && ['anchor.md','jump.txt','preview.html','sample.pdf'].includes(path)){
    const contents=path==='anchor.md'?'# Link fixture\n[Jump to 88](./jump.txt#L88)':path==='jump.txt'?Array.from({length:130},(_,i)=>'line-'+(i+1)).join('\n'):path==='sample.pdf'?'%PDF-1.4':qaFiles.get(path)![1].toString('utf8')
    ok({relativePath:c.relativePath,contents,byteLength:contents.length,truncated:false});return
  }
  const body=c.relativePath==='online.md'""")
mock=mock.replace('close(ws){watchers.delete(ws)','close(ws){qaObservers.delete(ws);watchers.delete(ws)')
mock=mock.replace('for(const peer of qaObservers)peer.send(chunk({threadId:a.id,type:\'navigated\',tabId:info.tab}))',
 'for(const peer of qaObservers){try{peer.send(chunk({threadId:a.id,type:\'navigated\',tabId:info.tab}))}catch{qaObservers.delete(peer)}}')
assert len('/api/assets/fixture/')==20

# Synthetic catalog entries for draft inspection. No repository or directory is created.
patch('    serverBrowser:true,pullRequests:true,','    fileAttachments:{maxUploadBytes:2097152},serverBrowser:true,pullRequests:true,')
patch("capabilities:{threadStop:true,", "capabilities:{fileAttachments:{maxUploadBytes:2097152},threadStop:true,")
patch("  ok({...config,settings:", "  ok({...config,newProjectsRoot:'/work/sandbox',settings:")
patch(" if(frame.tag==='server.getConfig'){",''' if(frame.tag==='sourceControl.lookupRepository' && c.provider==='github' && c.repository==='qa/nested'){
  ok({url:'https://fixture.invalid/qa/nested.git'});return
 }
 if(frame.tag==='workspace.listFolders'){
  ok({folders:[{name:'QA nested',path:'libs/nested',state:'git',hasCommits:true},
    {name:'QA bare',path:'libs/bare',state:'git',hasCommits:false}]});return
 }
 if(frame.tag==='server.getConfig'){''')

# Visible tool detail in a conversation separate from review and workspace tests.
patch("visibleTurnItems:feeds.get(id),runtimeRequests:[],runs:[]",'''visibleTurnItems:feeds.get(id),runtimeRequests:[],
    messages:id==='qa-queue'?[{id:'qa-user-msg',threadId:id,role:'user',text:'QA queued fixture'}]:[],
    runs:id==='qa-queue'?[{id:'qa-run',threadId:id,userMessageId:'qa-user-msg',status:'queued',
      modelSelection,queuePosition:0,queueHeld:true}]:[]''')
patch("const json=(obj:any)",r'''const queueThread=add('QA isolated queue','p1','running','qa-queue')
append(queueThread,'QA queue owner')
const qaTool=add('QA isolated tool','p1','completed','qa-tool-thread')
append(qaTool,'QA view resource')
Object.assign(feeds.get(qaTool.id)![0].item,{type:'dynamic_tool',toolName:'qa.tools.view',
  output:{t3McpApp:{attachmentId:'qa-doc',server:'qa.tools',tool:'view',resourceUri:'ui://qa/hub'}}})
append(qaTool,'QA tool response')
const json=(obj:any)''')
patch(" if(p==='/api/auth/websocket-ticket/media')",r''' if(p==='/api/assets/fixture/tool.html'){
   const html=`<p>QA tool document</p><script>
   const pipe=new MessageChannel()
   const request=(id,method,params)=>parent.postMessage({jsonrpc:'2.0',id,method,params},'*')
   pipe.port1.onmessage=({data})=>{
     if(data.alive!==undefined){pipe.port1.postMessage({alive:data.alive});return}
     const reply=data.message
     if(reply?.error) return
     if(reply.id===1 && reply.result.hostCapabilities?.serverTools)
       request(2,'resources/read',{uri:'ui://fixture/file',threadId:'bad',itemId:'bad'})
     if(reply.id===2 && reply.result.contents?.[0]?.text==='fixture resource')
       request(3,'tools/call',{name:'qa-edit',arguments:{key:'value'},readOnly:true})
     if(reply.id===3 && reply.result.content?.[0]?.text==='QA OK')
       request(4,'ui/update-model-context',{content:[{type:'text',text:'QA context'}],conversationThreadId:'bad'})
     if(reply.id===4) request(5,'tools/call',{name:'qa-complete'})
   }
   parent.postMessage({t3:"t3-mcp-app-document",proof:"synthetic-proof"},"*",[pipe.port2])
   request(1,'ui/initialize',{})
   </script>`
   return new Response(html,{headers:{'Content-Type':'text/html'}})
 }
 if(p==='/api/auth/websocket-ticket/media')''')
patch(" if(frame.tag==='filesystem.browse'){",r''' if(frame.tag.startsWith('mcpApps.')){
   if(c.threadId!==qaTool.id || c.itemId!==feeds.get(qaTool.id)![0].sourceItemId){fail();return}
   if(frame.tag==='mcpApps.readResource' && c.uri==='ui://fixture/file'){
     ok({contents:[{uri:c.uri,text:'fixture resource'}]});return
   }
   if(frame.tag==='mcpApps.toolInfo' && ['qa-edit','qa-complete'].includes(c.name)){
     ok({callable:true,readOnly:false});return
   }
   if(frame.tag==='mcpApps.callTool' && c.name==='qa-edit' && c.arguments?.key==='value'){
     ok({content:[{type:'text',text:'QA OK'}]});return
   }
   if(frame.tag==='mcpApps.updateModelContext' && c.conversationThreadId===qaTool.id &&
      c.content?.[0]?.text==='QA context'){ok();return}
   fail();return
 }
 if(frame.tag==='filesystem.browse'){''')
mock=mock.replace("from './review-fixture'","from '../tests/review-fixture'").replace("from './settings-fixture'","from '../tests/settings-fixture'")
if '--attachments' in sys.argv:
    patch("const qaObservers=",r"""
const qaAttachmentUrls=new Map([
   ['preview-a','picture.png'],['preview-b','picture.png'],['preview-voice','silent.wav'],
   ['preview-pdf','sample.pdf'],['preview-book','book.epub']])
const qaObservers=""")
    patch("  const asset=c.resource","""  const asset=c.resource
  if(asset?._tag==='attachment' && asset.attachmentId==='qa-doc' && asset.renderIntent==='mcp-app' && asset.mcpAppDocumentId){
    ok({relativeUrl:'/api/assets/fixture/tool.html',expiresAt:Date.now()+60000,mcpAppDocumentProof:'synthetic-proof'});return
  }
  if(asset?._tag==='attachment' && qaAttachmentUrls.has(asset.attachmentId)){
    ok({relativeUrl:'/api/assets/fixture/'+qaAttachmentUrls.get(asset.attachmentId),expiresAt:Date.now()+60000});return
  }""")
    patch("const json=(obj:any)",r"""
const mediaBlobs=[...qaAttachmentUrls.entries()].map(([id,path])=>{
 const body=path==='picture.png'?frameFixture:qaFiles.get(path)![1]
 return {type:path==='picture.png'?'image':'file',id,name:id==='preview-voice'?'Voice.wav':path==='picture.png'?id+'.png':path,
   sizeBytes:body.length,mimeType:path==='picture.png'?'image/png':qaFiles.get(path)![0]}
})
feeds.get(a.id)![0].item.attachments=mediaBlobs
const json=(obj:any)""")
# Exercise the mobile subscription contract. A legacy getConfig fallback would hide a missing stream.
patch('usageLimitSources:(config.usageLimitSources || []).filter((s:any)=>!!sourcesQA[s.id])','usageLimitSources:[]')
if '--device-stream' in sys.argv:
    from device_stream_fixture import with_device_stream
    mock=with_device_stream(mock)
if '--bubble' in sys.argv:
    start=mock.index("append(a,",mock.index("append(a,")+1)
    mock=mock[:start]+"""append(a,'Hi',true)
append(a,'QA-flow 这是一个用于测试换行的纯文本消息，查看文字是否完全落在气泡内部并且最后几个字都能显示。',true)
"""+mock[start:]
(local/'thread-preview-mock.ts').write_text(mock)

# Only rewrite the throwaway QA copy used by the parent simulator harness.
if '--qa-endpoints' in sys.argv:
    qa=local/'qa/entry/src/main/ets'
    assert 'http://127.0.0.1:45820' in (qa/'Studio.ets').read_text()
    page=qa/'pages/PreviewExport.ets'
    assert page.resolve().is_relative_to((local/'qa').resolve()) and not page.is_symlink()
    page.write_text(page.read_text().replace('this.receive(session.origin+path',"this.receive('http://127.0.0.1:45820'+path"))
    page=qa/'pages/PreviewProtocol.ts'
    assert page.resolve().is_relative_to((local/'qa').resolve()) and not page.is_symlink()
    raw=page.read_text()
    if 'ws://127.0.0.1:45820' not in raw:
        assert raw.count("'wss://'+origin.slice(8)")==2
        assert raw.count("return origin+'/api/device-hub/")==1
        page.write_text(raw.replace("'wss://'+origin.slice(8)","'ws://127.0.0.1:45820'").replace("return origin+'/api/device-hub/","return 'http://127.0.0.1:45820/api/device-hub/"))
print('Wrote loopback fixture .local/thread-preview-mock.ts')
