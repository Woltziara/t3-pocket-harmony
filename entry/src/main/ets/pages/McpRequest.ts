interface Block { type:string; text?:string; data?:string; mimeType?:string; uri?:string; name?:string; resource?:Resource }
interface Resource { uri:string; text?:string; blob?:string }
interface ToolInfo { callable:boolean; readOnly:boolean }
interface ToolQuery { threadId:string; itemId:string; name:string }
interface ToolCall extends ToolQuery { arguments:Object }
interface ToolResult { content:Block[]; structuredContent?:Object; isError?:boolean; _meta?:Object }
interface ReadRequest { threadId:string; itemId:string; uri:string }
interface ModelContext {
  threadId:string; itemId:string; conversationThreadId:string; content?:Object[]; structuredContent?:Object
}
export interface DocumentRequest {
  seq:number; method?:string; uri?:string; name?:string; arguments?:Object; content?:Object[]; structuredContent?:Object
}
export interface DocumentReply { seq:number; data?:Object; error?:string }
export interface DocumentHost {
  threadId:string; itemId:string; conversationThreadId:string
  current:()=>boolean
  send:(method:string,body:Object)=>Promise<Object>
  confirm:(title:string,detail:string,button:string)=>Promise<boolean>
}

function record(value:Object|undefined):boolean {
  return !!value && typeof value==='object' && !Array.isArray(value)
}

function validBlock(block:Block):boolean {
  if (!block) return false
  switch (block.type) {
    case 'text': return typeof block.text==='string'
    case 'audio':
    case 'image': return typeof block.data==='string' && typeof block.mimeType==='string'
    case 'resource_link': return typeof block.uri==='string' && typeof block.name==='string'
    case 'resource':
      return typeof block.resource?.uri==='string' &&
        (typeof block.resource.text==='string' || typeof block.resource.blob==='string')
    default: return false
  }
}

function normalize(result:ToolResult):ToolResult {
  const data:ToolResult={content:Array.isArray(result.content)?result.content.filter(validBlock):[]}
  if (record(result.structuredContent)) data.structuredContent=result.structuredContent
  if (record(result._meta)) data._meta=result._meta
  if (result.isError===true) data.isError=true
  return data
}

export async function documentRequest(host:DocumentHost,event:DocumentRequest):Promise<DocumentReply> {
  const reply:DocumentReply={seq:event.seq,error:'请求参数无效'}
  if (!host.current() || !host.threadId || !host.itemId || !host.conversationThreadId) return reply
  try {
    if (event.method===undefined && typeof event.uri==='string' && event.uri.trim() && event.uri.length<=4096) {
      const read:ReadRequest={threadId:host.threadId,itemId:host.itemId,uri:event.uri}
      reply.error='无法读取资源'
      reply.data=await host.send('mcpApps.readResource',read)
    } else if (event.method==='tools/call') {
      if (typeof event.name!=='string' || !event.name.trim() || !event.arguments || !record(event.arguments)) return reply
      const query:ToolQuery={threadId:host.threadId,itemId:host.itemId,name:event.name}
      reply.error='无法确认工具权限'
      const info=await host.send('mcpApps.toolInfo',query) as ToolInfo
      if (!host.current() || info.callable!==true) {
        reply.error='此应用无权调用该工具'
        return reply
      }
      if (info.readOnly!==true && !await host.confirm('运行工具 '+query.name,JSON.stringify(event.arguments,null,2),'允许运行')) {
        reply.error='用户已拒绝运行'
        return reply
      }
      if (!host.current()) return reply
      const call:ToolCall={threadId:host.threadId,itemId:host.itemId,name:query.name,arguments:event.arguments}
      reply.error='未收到工具结果，请先核对执行状态'
      reply.data=normalize(await host.send('mcpApps.callTool',call) as ToolResult)
    } else if (event.method==='ui/update-model-context') {
      const context:ModelContext={threadId:host.threadId,itemId:host.itemId,conversationThreadId:host.conversationThreadId}
      if (event.content!==undefined) {
        if (!Array.isArray(event.content)) return reply
        context.content=event.content
      }
      if (event.structuredContent!==undefined) {
        if (!record(event.structuredContent)) return reply
        context.structuredContent=event.structuredContent
      }
      const detail=event.content===undefined && event.structuredContent===undefined?'清除此应用提供的上下文':
        JSON.stringify([event.content,event.structuredContent],null,2)
      if (!await host.confirm('更新当前对话的模型上下文',detail,'允许更新') || !host.current()) {
        reply.error='用户已拒绝更新'
        return reply
      }
      reply.error='未收到上下文更新回执'
      await host.send('mcpApps.updateModelContext',context)
      reply.data={}
    } else return reply
    reply.error=undefined
  } catch (_) { /* Keep Studio diagnostics out of the frame. */ }
  return reply
}
