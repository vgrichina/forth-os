// SPDX-License-Identifier: GPL-2.0-only
// Little endian ELF32 ARM. Supply our linked .o first with --need.
const fs = require('fs'), args = process.argv.slice(2)
function elf(path) {
  const b = fs.readFileSync(path), u = i => b.readUInt32LE(i)
  if (u(0)!==0x464c457f || b[4]!==1 || b[5]!==1 || b.readUInt16LE(18)!==40)
    throw Error(path+' needs ELF32 LE ARM')
  const sections = Array.from({length:b.readUInt16LE(48)}, (_,i)=>{
    const s = u(32)+40*i, a = u(s+16)
    return {name:u(s), link:u(s+24), data:b.subarray(a,a+u(s+20))}
  })
  const names=sections[b.readUInt16LE(50)].data
  for(const s of sections) sections[str(names,s.name)] = s
  return sections
}
const str=(b,i)=>b.toString('ascii',i,b.indexOf(0,i))
if(args[0]==='--check'){
  const n=args[1], e=elf(n+'.test.o'), code=e['.text'].data
  if(e['.rel.text']) throw Error('unlinked')
  if(fs.existsSync(n+'.inc')){
    const words=fs.readFileSync(n+'.inc','utf8').trim().split(',').slice(0,-1)
    if(words.length*4!==code.length || words.some((w,i)=>Number(w)!==code.readUInt32LE(i*4))) throw Error(n+' encoding')
    console.log(n,words.length)
  }
  fs.writeFileSync(n+'.bin',code)
  process.exit()
}
const need=new Set(['module_layout']), found=new Map()
if(args[0]==='--need'){
  args.shift()
  const e=elf(args.shift()), sym=e['.symtab'], b=sym.data
  for(let i=16;i<b.length;i+=16)
    if(!b.readUInt16LE(i+14) && b[i+12]>>4===1) need.add(str(e[sym.link].data,b.readUInt32LE(i)))
} else for(const s of '__cpu_online_mask __get_free_pages __sw_hweight32 arm_heavy_mb cpu_bit_bitmap cpu_down free_pages get_zeroed_page idmap_pgd init_uts_ns ioremap iounmap kernel_restart memcpy of_machine_is_compatible of_property_read_string of_root param_ops_bool register_syscore_ops set_cpus_allowed_ptr strcmp unregister_syscore_ops'.split(' ')) need.add(s)
need.delete('__this_module') // made by modpost
for(const path of args){
  const b=elf(path).__versions?.data
  if(!b || b.length%64) throw Error(path+' missing or malformed __versions')
  for(let i=0;i<b.length;i+=64){
    const name=str(b.subarray(i,i+64),4), crc=b.readUInt32LE(i)
    if(found.has(name) && found.get(name)!==crc) throw Error('conflict '+name)
    found.set(name,crc)
    need.delete(name)
  }
}
for(const [name,crc] of found) console.log(name,'0x'+crc.toString(16).padStart(8,'0'))
console.error('missing',...need)
