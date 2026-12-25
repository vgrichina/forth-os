// Read-only local PE fixtures. A file may have several nonoverlapping
// ranges. An absent range fails the whole read, even across a boundary.
function wineFiles(host, getExports) {
  const memory=host.memory.buffer, d=new DataView(memory);
  const files=new Map(), handles=new Map();
  let next=65536;
  const guest=p=>getExports().guest_to_wasm(p)>>>0;
  const put=(p,n)=>d.setUint32(p,n,true);
  const normalize=s=>s.replace(/\\/g,'/').toLowerCase().replace(/^\.\//,'');
  function mount(name,size,start,bytes){
    name=normalize(name);
    if(!(bytes instanceof Uint8Array)||!Number.isSafeInteger(size)||size<0||size>2147483647||
       !Number.isSafeInteger(start)||start<0||start+bytes.length>size)throw Error('Invalid file range');
    let f=files.get(name);
    if(!f){f={name,size,ranges:[]};files.set(name,f);}
    if(f.size!==size)throw Error('Conflicting file sizes');
    const end=start+bytes.length;
    for(const r of f.ranges)if(start<r.end&&end>r.start)throw Error('Overlapping file ranges');
    f.ranges.push({start,end,bytes});
  }
  function open(p,access,creation,flags,wide,out){
    let path='';
    for(let i=0;i<512;i++){
      const c=wide?d.getUint16(p+2*i,true):d.getUint8(p+i);
      if(!c)break;
      path+=String.fromCharCode(c);
    }
    const f=files.get(normalize(path));
    const error=!f?2:creation!==3||(access&0x40000000)?5:0;
    const h=error?-1:next++;
    if(!error)handles.set(h,{f,pos:0});
    if(out!==undefined){put(out,h);return error;}
    return h;
  }
  function read(h,buf,count,done){
    if(done)put(guest(done),0);
    const file=handles.get(h);
    if(!file)return 6;
    const {pos,f}=file;
    const n=Math.max(0,Math.min(count>>>0,f.size-pos));
    const parts=[];
    for(let at=pos;at<pos+n;){
      const r=f.ranges.find(r=>at>=r.start&&at<r.end);
      if(!r)return 30;
      const end=Math.min(pos+n,r.end);
      parts.push(r.bytes.subarray(at-r.start,end-r.start));
      at=end;
    }
    if(n){
      const dst=guest(buf);
      if(!dst || dst+n>memory.byteLength || guest(buf+n-1)!==dst+n-1)return 998;
      const bytes=new Uint8Array(memory,dst,n);
      let off=0;
      for(const part of parts){bytes.set(part,off);off+=part.length;}
    }
    if(done)put(guest(done),n);
    file.pos+=n;
    return 0;
  }
  function seek(h,low,high,mode,out){
    const file=handles.get(h);
    if(!file)return 6;
    if(mode<0||mode>2)return 87;
    const distance=high?d.getInt32(guest(high),true)*4294967296+(low>>>0):low|0;
    const pos=(mode===2?file.f.size:mode===1?file.pos:0)+distance;
    if(pos<0)return 131;
    if(pos>2147483647)return 87;
    if(high)put(guest(high),0);
    if(out)put(out,pos);
    file.pos=pos;
    return 0;
  }
  host.fs_create_file_result=open;
  host.fs_create_file=open;
  host.fs_close_handle=h=>handles.delete(h)?1:0;
  host.fs_read_file_result=read;
  host.fs_read_file=(...args)=>read(...args)===0?1:0;
  host.fs_get_file_size=h=>handles.has(h)?handles.get(h).f.size:-1;
  host.fs_file_size_result=(h,low,high)=>{
    if(!handles.has(h))return 6;
    put(low,handles.get(h).f.size);
    if(high)put(guest(high),0);
    return 0;
  };
  host.fs_seek_result=seek;
  host.fs_set_file_pointer=(h,low,mode)=>seek(h,low,0,mode,0)?-1:handles.get(h).pos;
  return mount;
}
if(typeof module!=='undefined')module.exports=wineFiles;
function mountStartup(mount,buffer){
  const d=new DataView(buffer), size=d.getUint32(0,true);
  let i=4;
  while(i<buffer.byteLength){
    const start=d.getUint32(i,true),n=d.getUint32(i+4,true);
    i+=8;
    mount('baseq2/pak0.pak',size,start,new Uint8Array(buffer,i,n));
    i+=n;
  }
}
if(typeof module!=='undefined')module.exports.mountStartup=mountStartup;
