"""Verify the actual native decoder input using two isolated synthetic H.264 fixtures."""
from base64 import b64encode
from pathlib import Path
import subprocess
from device_stream_fixture import _picture, _avcc

root=Path(__file__).resolve().parents[1]
synthetic=_picture('red','blue')
config,sample=_avcc(synthetic)
android=b'SEMU\x01\x01'+bytes(10)+synthetic

for mode, packets in [('sim',[(1,config[5:]),(2,sample[5:])]), ('emu',[(0,android)])]:
    source="""
import {DeviceH264} from './entry/src/main/ets/pages/DeviceStreamProtocol.ts'
const codec = new DeviceH264()
"""
    for tag,payload in packets:
        source+="for (const chunk of codec.parse(%d,new Uint8Array(Buffer.from('%s','base64')))) process.stdout.write(chunk.bytes)\n" % (
            tag,b64encode(payload).decode())
    converted=subprocess.check_output(['node','--input-type=module','-'],input=source.encode(),cwd=root)
    rgb=subprocess.check_output(['ffmpeg','-v','error','-f','h264','-i','-','-pix_fmt','rgb24','-f','rawvideo','-'],
                                input=converted,cwd=root)
    assert len(rgb)==160*288*3 and rgb[0]>220 and rgb[-1]>220, mode
    print(mode,'Annex B input verified by decoding red and blue bands')
