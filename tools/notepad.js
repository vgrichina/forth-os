// Phone test host for the Wine PE32 Notepad fixture. Wine owns the window
// surface and the edit buffer. Most unrelated imports are stubs.
function displayHost(host) {
  const surfaces=new Map(), windows=new Map();
  host.create_window=(id,style,x,y,w,h)=>{
    windows.set(id,{x,y,w,h});
    return id;
  };
  host.move_window=(id,x,y,w,h,flags)=>{
    const r=windows.get(id);
    if(!r)return;
    if(!(flags&1)){r.w=w;r.h=h;}
    if(!(flags&2)){r.x=x;r.y=y;}
  };
  host.get_window_rect=(id,p)=>{
    const r=windows.get(id);
    if(r)new Int32Array(host.memory.buffer,p,4).set([r.x,r.y,r.x+r.w,r.y+r.h]);
  };
  host.get_window_client_size=id=>{
    const r=windows.get(id);
    return r?r.w|(r.h<<16):0;
  };
  host.get_screen_size=()=>360|(720<<16);
  host.gdi_surface_create=(id,w,h,bpp,base,stride)=>{
    if (!id || w<=0 || h<=0 || stride<=0 || !base || base+stride*h>host.memory.buffer.byteLength) return 0;
    surfaces.set(id,{w,h,bpp,stride,base,hwnd:0});
    return 1;
  };
  host.gdi_surface_delete=id=>{surfaces.delete(id);return 1;};
  host.gdi_surface_attach=(id,hwnd)=>{
    const surface=surfaces.get(id);
    if(!surface)return 0;
    surface.hwnd=hwnd;
    return 1;
  };
  return {windows,surfaces};
}

// The Win32 DIB is top-down BGRX. Snapshot its non-client frame once.
// Our minimal graphics host has no font service, so draw the title and
// the EDIT control's actual ANSI text with the browser's canvas fonts.
function mountNotepad(e,memory,view) {
  const edit=e.get_focus_hwnd(), address=e.guest_alloc(4096);
  const canvas=document.getElementById('window'), keys=document.getElementById('keys');
  const frame=Array.from(view.surfaces.values()).find(s=>s.hwnd!==edit && view.windows.has(s.hwnd));
  if(!edit || !address || !frame || frame.bpp!==32 || frame.stride!==frame.w*4)
    throw new Error('No Notepad edit control or compatible window surface');
  const {w,h,base}=frame;
  canvas.width=w; canvas.height=h;
  const context=canvas.getContext('2d'), image=context.createImageData(w,h);
  const from=new Uint32Array(memory.buffer,base,w*h), to=new Uint32Array(image.data.buffer);
  for(let i=0;i<from.length;i++){
    const v=from[i];
    to[i]=0xff000000|((v&255)<<16)|(v&65280)|((v>>>16)&255);
  }
  context.putImageData(image,0,0);
  context.font='bold 14px sans-serif';
  context.fillStyle='#ffffff';
  context.fillText('Untitled - Notepad',9,17);
  const status=document.getElementById('status');
  function read(){
    const n=e.get_edit_text(edit,address,4096);
    const bytes=new Uint8Array(memory.buffer,e.guest_to_wasm(address),n);
    let text='';
    for(let i=0;i<n;i++)text+=String.fromCharCode(bytes[i]);
    return text;
  }
  function paint(){
    const text=read(), lines=[''];
    for(const c of text){
      if(c==='\r')continue;
      if(c==='\n')lines.push('');
      else {
        if(lines[lines.length-1].length>=34)lines.push('');
        lines[lines.length-1]+=c;
      }
    }
    context.fillStyle='#ffffff';
    context.fillRect(6,44,w-28,h-66);
    context.fillStyle='#101820';
    context.font='17px monospace';
    let y=62;
    for(const line of lines.slice(-10)){
      if(line)context.fillText(line,10,y);
      y+=22;
    }
    if(document.activeElement===keys){
      const last=lines[lines.length-1];
      context.fillRect(11+context.measureText(last).width,y-36,2,17);
    }
  }
  canvas.onclick=()=>{keys.focus();status.textContent='Editing in Notepad';paint();};
  keys.onkeydown=event=>{
    const key=event.key;
    const c=key==='Enter'?13:key==='Backspace'?8:key.length===1?key.charCodeAt(0):0;
    if(!c || c>255)return;
    event.preventDefault();
    e.send_message(edit,258,c,0);
    paint();
  };
  paint();
  return {ready:true,read,context};
}
if(typeof module!=='undefined')module.exports={displayHost,mountNotepad};
