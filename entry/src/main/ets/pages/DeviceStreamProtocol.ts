export interface DeviceScreen {
  width:number
  height:number
  orientation:string
  inputUnavailable?:boolean
}
export interface DevicePoint { x:number; y:number }
export interface DeviceChunk { tag:number; data:Uint8Array }

const directions=['portrait','landscape_left','portrait_upside_down','landscape_right']

export function deviceRotation(screen:DeviceScreen,ios:boolean):number {
  if (!ios || screen.width>screen.height) return 0
  const index=directions.indexOf(screen.orientation)
  return index===3 ? -90 : Math.max(index,0)*90
}

export function nextDirection(screen:DeviceScreen):string {
  return directions[(directions.indexOf(screen.orientation)+1)%4]
}

export function rawDevicePoint(x:number,y:number,rotation:number):DevicePoint {
  if (rotation===90) return {x:y,y:1-x}
  if (rotation===-90) return {x:1-y,y:x}
  if (rotation===180) return {x:1-x,y:1-y}
  return {x:x,y:y}
}

// Derive both transports from the already validated, paired screenshot endpoint.
export function streamPath(endpoint:string,device:string,sim:boolean,video:boolean):string {
  const split=endpoint.indexOf('/api/screenshot?device=')
  const query=endpoint.indexOf('&hostId=',split)
  if (split<0 || query<0 || !device || device==='.' || device==='..' || /[\\/]/.test(device)) {
    throw new Error('设备地址无效')
  }
  const base=endpoint.slice(0,split)
  const auth=endpoint.slice(query)
  const id=encodeURIComponent(device)
  if (sim && video) return base+'/helper/'+id+'/stream.avcc?'+auth.slice(1)
  const path=sim ? '/helper/ws?device='+id : '/ws?device='+id+'&frame-meta=1'
  return base.replace(/^http/,'ws')+path+auth
}

export class DevicePackets {
  private buffer:Uint8Array=new Uint8Array(65536)
  private length:number=0

  // A network callback may contain half a header, multiple frames, or both.
  push(bytes:Uint8Array):DeviceChunk[] {
    const total=this.length+bytes.length
    if (total>16*1024*1024) throw new Error('视频缓冲过大')
    if (total>this.buffer.length) {
      const larger=new Uint8Array(Math.max(total,this.buffer.length*2))
      larger.set(this.buffer.subarray(0,this.length))
      this.buffer=larger
    }
    this.buffer.set(bytes,this.length)
    this.length=total
    let offset=0
    const chunks:DeviceChunk[]=[]
    const view=new DataView(this.buffer.buffer)
    while (total-offset>=4) {
      const size=view.getUint32(offset,false)
      if (size>8*1024*1024) throw new Error('视频帧过大')
      if (total-offset<4+size) break
      if (size>0) chunks.push({tag:this.buffer[offset+4],data:this.buffer.slice(offset+5,offset+4+size)})
      offset+=4+size
    }
    if (offset) {
      this.buffer.copyWithin(0,offset,total)
      this.length-=offset
    }
    return chunks
  }
}

export interface CodecPacket { kind:number; bytes:Uint8Array }

function appendUnit(parts:Uint8Array[],source:Uint8Array,index:number,size:number):void {
  if (size<1 || index+size>source.length) throw new Error('无效的视频分段')
  const unit=new Uint8Array(size+4)
  unit[3]=1
  unit.set(source.subarray(index,index+size),4)
  parts.push(unit)
}

function joinUnits(parts:Uint8Array[]):Uint8Array {
  let length=0
  for (const part of parts) length+=part.length
  if (!length || length>8*1024*1024) throw new Error('无效的视频长度')
  const result=new Uint8Array(length)
  let offset=0
  for (const part of parts) {
    result.set(part,offset)
    offset+=part.length
  }
  return result
}

// OH_AVCodec consumes H.264 Annex B. serve-sim instead sends avcC and length-prefixed NAL units.
export class DeviceH264 {
  private lengthSize:number=0
  private waiting:boolean=true
  private parameterSets?:Uint8Array=undefined

  private description(bytes:Uint8Array):Uint8Array {
    if (bytes.length<7 || bytes[0]!==1) throw new Error('无效的视频描述')
    this.lengthSize=(bytes[4]&3)+1
    const parts:Uint8Array[]=[]
    const view=new DataView(bytes.buffer,bytes.byteOffset,bytes.length)
    let offset=5
    for(let section=0;section<2;section++) {
      const count=bytes[offset++] & (section===0 ? 31 : 255)
      if (!count) throw new Error('缺少编码参数')
      for(let i=0;i<count;i++) {
        const size=view.getUint16(offset,false)
        offset+=2
        appendUnit(parts,bytes,offset,size)
        offset+=size
      }
    }
    return joinUnits(parts)
  }

  private sample(bytes:Uint8Array):Uint8Array {
    const parts:Uint8Array[]=[]
    let offset=0
    while (offset<bytes.length) {
      let size=0
      if (offset+this.lengthSize>bytes.length || parts.length>=2048) throw new Error('无效的视频分段')
      for(let i=0;i<this.lengthSize;i++) size=size*256+bytes[offset++]
      appendUnit(parts,bytes,offset,size)
      offset+=size
    }
    return joinUnits(parts)
  }

  parse(tag:number,bytes:Uint8Array):CodecPacket[] {
    if (tag===1) {
      this.waiting=true
      this.parameterSets=this.description(bytes)
      return [{kind:1,bytes:this.parameterSets}]
    }
    if (tag===2 || tag===3) {
      if (!this.lengthSize || (this.waiting && tag===3)) return []
      this.waiting=false
      return [{kind:tag,bytes:this.sample(bytes)}]
    }
    if (tag!==0 || bytes.length<4) return []
    const view=new DataView(bytes.buffer,bytes.byteOffset,bytes.length)
    const meta=bytes.length>16 && view.getUint32(0,false)===0x53454d55 && bytes[4]===1
    const raw=meta ? bytes.subarray(16) : bytes
    let key=meta && (bytes[5]&1)!==0
    let picture=false
    let header=0
    for(let i=2;i+1<raw.length;i++) {
      if (raw[i]!==1 || raw[i-1] || raw[i-2]) continue
      const type=raw[i+1]&31
      if (type===7) header=i-2
      if (type===5) key=true
      if (type===1 || type===5) { picture=true;break }
    }
    if (!picture) {
      this.parameterSets=raw
      return []
    }
    if (this.waiting && !key) return []
    const packets:CodecPacket[]=[]
    if (this.waiting && this.parameterSets && !header) packets.push({kind:1,bytes:this.parameterSets})
    this.waiting=false
    packets.push({kind:key?2:3,bytes:raw})
    return packets
  }
}
