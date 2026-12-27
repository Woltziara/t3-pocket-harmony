// Synthetic fixtures only. Run with Bun, on loopback via HDC reverse forwarding.
const now=()=>new Date().toISOString()
const modelSelection={instanceId:'codex',model:'gpt-5.4'}
const projects=['差旅助手','工作台','设计实验室'].map((title,i)=>({id:'p'+i,title,defaultModelSelection:modelSelection}))
const threads:any[]=[], feeds=new Map<string,any[]>()
function add(title:string,projectId:string,status:string,id=crypto.randomUUID()){
 const t={id,projectId,title,status,updatedAt:now(),modelSelection}
 threads.unshift(t);feeds.set(id,[]);return t
}
function append(t:any,text:string,user=false,id=crypto.randomUUID()){
 t.updatedAt=now();t.latestVisibleMessage={id,text,updatedAt:t.updatedAt}
 feeds.get(t.id)!.push({item:{messageId:id,type:user?'user_message':'assistant_message',text}})
}
const a=add('修复周报导出','p1','running')
append(a,'请核对上个月的数据，确认导出的格式。',true)
append(a,'导出格式已经修复，正在检查跨月日期和空白行。')
append(add('出差行程卡片','p0','completed'),'行程卡片已调整。现在可以直接看到登机时间。')
append(add('移动端导航','p2','completed'),'横向布局已经更新。')
append(add('周会摘要','p1','completed'),'本周的摘要已整理好。')
const json=(obj:any)=>Response.json(obj)
Bun.serve({hostname:'127.0.0.1',port:45820,async fetch(req,server){
 const p=new URL(req.url).pathname
 if(p==='/ws' && server.upgrade(req)) return
 if(p==='/oauth/token') return json({token_type:'Bearer',access_token:'local-fixture'})
 if(p==='/api/auth/websocket-ticket') return json({ticket:'test'})
 if(p.endsWith('/shell')) return json({projects,threads})
 const id=p.split('/')[4]
 if(feeds.has(id))return json({threadId:id,items:feeds.get(id)})
 return new Response('missing',{status:404})
},websocket:{message(ws,msg){
 const c=JSON.parse(msg.toString()).payload
 if(c.type==='thread.create') add(c.title,c.projectId,'idle',c.threadId)
 if(c.type==='message.dispatch'){
  const t=threads.find(t=>t.id===c.threadId)
  append(t,c.text,true,c.messageId)
  t.status='running'
  setTimeout(()=>{t.status='completed';append(t,'已收到「'+c.text+'」。两项日期测试都已通过。')},1300)
 }
 ws.send(JSON.stringify({_tag:'Exit',requestId:'1',exit:{_tag:'Success',value:{sequence:9}}}))
}}})
