// The host can see only the mounted bytes. Verify Win32 result pointers,
// independent cursors and all-or-nothing reads across unmounted regions.
const assert=require('assert').strict;
const files=require('../tools/winefiles');
const startupRanges=require('../tools/winepak');
const buffer=new ArrayBuffer(1024), host={memory:{buffer}};
const mount=files(host,()=>({guest_to_wasm:p=>p+128}));
const d=new DataView(buffer), bytes=new Uint8Array(buffer);
const get=p=>d.getUint32(p,true);
function open(name='BASEQ2\\pak0.pak'){
  bytes.set(Buffer.from(name+'\0'),0);
  assert.equal(host.fs_create_file_result(0,-2147483648,3,128,0,64),0);
  return get(64);
}
const pack=Buffer.alloc(16384);
pack.write('PACK');pack.writeUInt32LE(16320,4);pack.writeUInt32LE(64,8);
pack.write('default.cfg',16320);pack.writeUInt32LE(8192,16376);pack.writeUInt32LE(6,16380);
pack.write('sample',8192);
const index=startupRanges(pack);
files.mountStartup(mount,index.buffer.slice(index.byteOffset,index.byteOffset+index.length));
const a=open(),b=open('./baseq2/pak0.pak');
assert.notEqual(a,b);
assert.equal(host.fs_file_size_result(a,68,4),0);
assert.equal(get(68),16384);
assert.equal(host.fs_seek_result(a,-8192,0,2,72),0);
assert.equal(get(72),8192);
assert.equal(host.fs_read_file_result(a,32,6,8),0);
assert.equal(Buffer.from(bytes.slice(160,166)).toString(),'sample');
assert.equal(get(136),6);
assert.equal(host.fs_read_file_result(b,32,4,8),0);
assert.equal(get(160),0x4b434150);
assert.equal(host.fs_set_file_pointer(b,4094,0),4094);
assert.equal(host.fs_read_file_result(b,32,4,8),30);
assert.equal(get(136),0);
assert.equal(get(160),0x4b434150);
assert.equal(host.fs_set_file_pointer(b,0,1),4094);
mount('baseq2/pak0.pak',16384,4096,Uint8Array.of(1,2));
assert.equal(host.fs_read_file_result(b,32,4,8),0);
assert.equal(get(160),0x02010000);
assert.equal(host.fs_set_file_pointer(a,-2,2),16382);
assert.equal(host.fs_read_file_result(a,32,40,8),0);
assert.equal(get(136),2);
assert.equal(host.fs_close_handle(a),1);
assert.equal(host.fs_read_file_result(a,32,1,8),6);
assert.throws(()=>mount('baseq2/pak0.pak',16384,4095,Uint8Array.of(0)));
assert.throws(()=>startupRanges(Buffer.from('invalid')));
console.log('ok Wine startup archive and read-only handles');
