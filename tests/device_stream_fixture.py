"""Opt-in synthetic stream for the loopback thread preview mock only."""
from base64 import b64encode
import re
import subprocess


def _b64(data):
    return "Buffer.from('" + b64encode(data).decode() + "','base64')"


def _picture(top, bottom):
    return subprocess.check_output([
        'ffmpeg','-loglevel','error','-f','lavfi','-i',
        f'color=c={top}:s=160x288,drawbox=x=0:y=144:w=160:h=144:color={bottom}:t=fill',
        '-frames:v','1','-c:v','libx264','-profile:v','baseline','-f','h264','-'
    ])


def _packet(tag, payload):
    return (len(payload)+1).to_bytes(4,'big') + bytes([tag]) + payload


def _avcc(data):
    units = re.split(rb'\x00\x00\x00?\x01',data)[1:]
    sps = next(n for n in units if n[0] & 31 == 7)
    pps = next(n for n in units if n[0] & 31 == 8)
    config = (b'\x01'+sps[1:4]+b'\xff\xe1'+len(sps).to_bytes(2,'big')+sps
              +b'\x01'+len(pps).to_bytes(2,'big')+pps)
    picture = b''.join(len(n).to_bytes(4,'big')+n for n in units if n[0] & 31 not in (7,8))
    return _packet(1,config), _packet(2,picture)


def with_device_stream(mock):
    assert "hostname:'127.0.0.1',port:45820" in mock
    assert "/api/device-hub/vendor/serve-sim/api/screenshot" in mock
    config, sim = _avcc(_picture('red','blue'))
    emu = b'SEMU\x01\x01'+bytes(10)+_picture('lime','magenta')

    def inject(anchor, addition):
        nonlocal mock
        assert mock.count(anchor) == 1, anchor
        mock=mock.replace(anchor, addition+'\n'+anchor)

    inject('const json=(obj:any)', """
const deviceQA={events:[] as any[],video:0,sim:0,emu:0}
const recordDevice=(event:any)=>{
 deviceQA.events.push(event)
 if(deviceQA.events.length>200)deviceQA.events.shift()
}
const qaConfig=%s
const qaSim=%s
const qaEmu=%s
const qaScreens=['portrait','landscape_left','portrait_upside_down','landscape_right']
const qaTimers=new WeakMap<any,ReturnType<typeof setInterval>>()
function sendScreen(ws:any,orientation:string){
 const data=JSON.stringify({width:160,height:288,orientation,inputUnavailable:false})
 ws.send(Buffer.concat([Buffer.from([0x82]),Buffer.from(data)]))
}"""%(_b64(config),_b64(sim),_b64(emu)))
    inject(" if(u.searchParams.get('wsTicket')==='isolated-media'){", """
 if(p==='/qa/device-stream-state') return json(deviceQA)""")
    inject("   if(p==='/api/preview-stream/ws'", """
   const host=u.searchParams.get('hostId')
   if(host==='qa-a' && p==='/api/device-hub/vendor/serve-sim/helper/demo-1/stream.avcc'){
     deviceQA.video++
     let tick:ReturnType<typeof setInterval>
     const stream=new ReadableStream({
       start(controller){
         controller.enqueue(qaConfig.subarray(0,3))
         controller.enqueue(Buffer.concat([qaConfig.subarray(3),qaSim]))
         tick=setInterval(()=>controller.enqueue(qaSim),180)
       },
       cancel(){clearInterval(tick);deviceQA.video--}
     })
     return new Response(stream,{headers:{'Content-Type':'application/octet-stream','Cache-Control':'no-store'}})
   }
   if(u.searchParams.get('device')==='demo-1'){
     if(host==='qa-a' && p==='/api/device-hub/vendor/serve-sim/helper/ws' &&
       server.upgrade(req,{data:{type:'qa-sim'}}))return
     if(host==='qa-b' && p==='/api/device-hub/vendor/serve-emu/ws' && u.searchParams.get('frame-meta')==='1' &&
       server.upgrade(req,{data:{type:'qa-emu'}}))return
   }""")
    inject(" if(info?.type==='browse'){\n   const n=", """
 if(info?.type==='qa-sim'){
   deviceQA.sim++
   sendScreen(ws,'portrait')
   ws.send(Buffer.from([0x83]))
   return
 }
 if(info?.type==='qa-emu'){
   deviceQA.emu++
   ws.send(qaEmu)
   qaTimers.set(ws,setInterval(()=>ws.send(qaEmu),180))
   return
 }""")
    inject(" if(info?.type==='tunnel'){", """
 if(info?.type==='qa-sim' || info?.type==='qa-emu'){
   try {
     const sim=info.type==='qa-sim'
     const packet=Buffer.from(msg)
     const tag=sim?packet[0]:0
     const value=JSON.parse(packet.subarray(sim?1:0).toString())
     if(sim && tag===7 && qaScreens.includes(value.orientation)){
       sendScreen(ws,value.orientation)
       recordDevice({host:'qa-a',tag,orientation:value.orientation})
     }else if(sim && tag===3 && ['begin','move','end'].includes(value.type)){
       recordDevice({host:'qa-a',tag,phase:value.type,x:value.x,y:value.y})
     }else if(!sim && value.type==='touch'){
       recordDevice({host:'qa-b',tag,phase:value.action,x:value.x,y:value.y})
     }else if((sim && tag===4) || !sim){
       recordDevice({host:sim?'qa-a':'qa-b',tag,button:sim?value.button:value.type})
     }
   }catch{ws.close(1008)}
   return
 }""")
    marker="close(ws){qaObservers.delete(ws)"
    assert mock.count(marker)==1
    return mock.replace(marker, """close(ws){
 const deviceRole=(ws.data as any)?.type
 if(deviceRole==='qa-emu'){clearInterval(qaTimers.get(ws));deviceQA.emu--}
 if(deviceRole==='qa-sim')deviceQA.sim--
 qaObservers.delete(ws)""")
