// Exercise Wine's OpenGL encoder and software rasterizer with the same
// guest memory and opcode ABI as the Windows OpenGL entry points.
function wineGL(e,memory){
  const stack=e.guest_to_wasm(e.guest_alloc(96));
  const words=new Int32Array(memory.buffer,stack,24);
  const floats=new Float32Array(memory.buffer,stack,24);
  function call(op,args,fp){
    words.fill(0);
    (fp?floats:words).set(args,1);
    return e.gl_wat_encoder_call(op,stack,0);
  }
  let texture;
  function setup(stream){
    words.set([0,0,0,8,8]);
    e.gl_mtx_observe(20,stack); // viewport
    e.gl_mtx_set_mode(5888);e.gl_mtx_load_identity();
    e.gl_mtx_set_mode(5889);e.gl_mtx_load_identity();
    e.gl_mtx_ortho(-1,1,-1,1,-1,1);
    e.gl_sw_set_enabled(stream?0:1);
    const p=e.guest_alloc(8);
    texture=e.guest_to_wasm(p);
    new Uint8Array(memory.buffer,texture,8).set([255,0,0,255,0,0,255,255]);
    call(42,[3553,7]); // bind texture
    call(96,[3553,10240,9728]);call(96,[3553,10241,9728]);
    call(45,[3553,0,6408,2,1,0,6408,5121,p]);
    call(10,[3553]);
    return e.gl_sw_tex_uploads();
  }
  function draw(flip){
    call(25,[1,1,1,1],true);
    call(21,[7]); // GL_QUADS
    for(const x of [0,1,3,2]){
      call(28,[flip?1-(x&1):x&1,x>>1],true);
      call(30,[(x&1)*2-1,(x>>1)*2-1,0],true);
    }
    call(22,[]);
    return e.gl_sw_triangles();
  }
  function sample(){
    const p=e.gl_sw_entry();
    if(!p)throw Error('No Wine GL drawable');
    const d=new DataView(memory.buffer,p,24);
    const pitch=d.getUint16(18,true);
    const row=new Uint32Array(memory.buffer,d.getUint32(20,true)+(d.getUint16(14,true)-4)*pitch,8);
    return [row[2]&16777215,row[6]&16777215].join(',');
  }
  let vertices;
  function arrays(){
    const points=e.guest_alloc(64);
    vertices=new Float32Array(memory.buffer,e.guest_to_wasm(points),16);
    call(88,[2,5126,16,points]);
    call(100,[2,5126,16,points+8]);
    call(86,[32884]);call(86,[32888]);
  }
  function encodeArrays(flip){
    if(!vertices)arrays();
    let j=0;
    for(const x of [0,1,3,2]){
      vertices[j++]=(x&1)*2-1;
      vertices[j++]=(x>>1)*2-1;
      vertices[j++]=flip?1-(x&1):x&1;
      vertices[j++]=x>>1;
    }
    e.gl_wat_stream_flush();
    call(108,[7,0,4]); // glDrawArrays(GL_QUADS, 0, 4)
    if(e.gl_wat_stream_commands()!==1)throw Error("Expected one array draw");
    return e.gl_wat_stream_base();
  }
  function encode(flip){
    e.gl_wat_stream_flush();
    draw(flip);
    if(e.gl_wat_stream_commands()!==1)throw Error('Expected one draw');
    return e.gl_wat_stream_base();
  }
  return {setup,draw,sample,encode,encodeArrays,tex:()=>texture};
}
if(typeof module!=='undefined')module.exports=wineGL;
