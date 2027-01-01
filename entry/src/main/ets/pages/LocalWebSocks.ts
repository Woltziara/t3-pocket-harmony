// ArkWeb uses SOCKS4 or SOCKS5 depending on the Web kernel. Parse only CONNECT.
// Reject before minting a Studio ticket. Never resolve names with device DNS.
export interface LocalWebConnect {
  port:number
  reply:ArrayBuffer
  payload:ArrayBuffer
}

function localBytes(bytes:Uint8Array,start:number,end:number):boolean {
  if (end-start>32) return false
  let value=''
  for(let i=start;i<end;i++) value+=String.fromCharCode(bytes[i])
  return /^(localhost\.?|127\.0\.0\.1|\[::1\]|::1)$/i.test(value)
}

export class LocalWebSocks {
  private pending:Uint8Array=new Uint8Array(0)
  private greeting:boolean=false
  private finished:boolean=false

  feed(data:ArrayBuffer,respond:(bytes:ArrayBuffer)=>void):LocalWebConnect | undefined {
    if (this.finished || data.byteLength>1024*1024) throw new Error('无效的代理连接')
    const bytes=new Uint8Array(this.pending.length+data.byteLength)
    bytes.set(this.pending)
    bytes.set(new Uint8Array(data),this.pending.length)
    this.pending=bytes
    if (!bytes.length) return undefined
    if (bytes[0]===4 && !this.greeting) {
      if (bytes.length<9) return undefined
      if (bytes[1]!==1) throw new Error('仅支持 CONNECT')
      let end=bytes.indexOf(0,8)
      if (end<0 && bytes.length<264) return undefined
      if (end<0 || end>263) throw new Error('用户字段过长')
      if (bytes[4]===0 && bytes[5]===0 && bytes[6]===0 && bytes[7]!==0) {
        const start=end+1
        end=bytes.indexOf(0,start)
        if (end<0 && bytes.length-start<=32) return undefined
        if (end<0 || !localBytes(bytes,start,end)) throw new Error('仅支持回环地址')
      } else if (bytes[4]!==127 || bytes[5]!==0 || bytes[6]!==0 || bytes[7]!==1) {
        throw new Error('仅支持回环地址')
      }
      return this.request(bytes[2]*256+bytes[3],end+1,[0,90,0,0,0,0,0,0])
    }
    if (bytes[0]!==5) throw new Error('无效的代理协议')
    if (!this.greeting) {
      if (bytes.length<2 || bytes.length<2+bytes[1]) return undefined
      if (!bytes.slice(2,2+bytes[1]).includes(0)) throw new Error('无效的代理认证方式')
      this.greeting=true
      respond(new Uint8Array([5,0]).buffer)
      this.pending=bytes.slice(2+bytes[1])
      return this.feed(new ArrayBuffer(0),respond)
    }
    if (bytes.length<5) return undefined
    if (bytes[1]!==1 || bytes[2]!==0) throw new Error('仅支持 CONNECT')
    let end=0
    if (bytes[3]===1) {
      end=8
      if (bytes.length<end+2) return undefined
      if (bytes[4]!==127 || bytes[5]!==0 || bytes[6]!==0 || bytes[7]!==1) throw new Error('仅支持回环地址')
    } else if (bytes[3]===3) {
      end=5+bytes[4]
      if (bytes.length<end+2) return undefined
      if (!localBytes(bytes,5,end)) throw new Error('仅支持回环地址')
    } else if (bytes[3]===4) {
      end=20
      if (bytes.length<end+2) return undefined
      for(let i=4;i<19;i++) if(bytes[i]!==0) throw new Error('仅支持回环地址')
      if (bytes[19]!==1) throw new Error('仅支持回环地址')
    } else throw new Error('地址类型无效')
    return this.request(bytes[end]*256+bytes[end+1],end+2,[5,0,0,1,0,0,0,0,0,0])
  }

  private request(port:number,end:number,response:number[]):LocalWebConnect {
    if (!port) throw new Error('端口无效')
    this.finished=true
    const rest=this.pending.slice(end).buffer
    this.pending=new Uint8Array(0)
    return {port:port,reply:new Uint8Array(response).buffer,payload:rest}
  }
}
