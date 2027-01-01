export const open: (surfaceId:string,width:number,height:number)=>number
export const push: (handle:number,data:Uint8Array,kind:number)=>number
export const poll: (handle:number)=>number[]
export const close: (handle:number)=>void
