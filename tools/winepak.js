// Stage the actual bytes needed for Quake II's pack scan and default.cfg.
// Offsets stay relative to the complete archive. Missing data is an I/O error.
const fs=require('fs');
function startupRanges(p){
  if(p.toString('ascii',0,4)!=='PACK')throw Error('Expected PACK header');
  const start=p.readUInt32LE(4),length=p.readUInt32LE(8);
  if(start<12||length%64||start+length>p.length)throw Error('Invalid pack directory');
  const ranges=[[0,4096],[start,start+length+4096]];
  for(let i=start;i<start+length;i+=64){
    const name=p.toString('ascii',i,i+56).split('\0')[0];
    const pos=p.readUInt32LE(i+56),n=p.readUInt32LE(i+60);
    if(pos+n>p.length)throw Error('Invalid pack entry');
    if(name.toLowerCase()==='default.cfg')ranges.push([pos,pos+n+4096]);
  }
  const merged=[];
  for(const [a,b] of ranges.sort((x,y)=>x[0]-y[0])){
    const last=merged[merged.length-1];
    if(last&&a<=last[1])last[1]=Math.max(last[1],b);
    else merged.push([a,b]);
  }
  const chunks=[Buffer.alloc(4)];
  chunks[0].writeUInt32LE(p.length);
  for(const [start,end] of merged){
    const bytes=p.subarray(start,end), header=Buffer.alloc(8);
    header.writeUInt32LE(start);header.writeUInt32LE(bytes.length,4);
    chunks.push(header,bytes);
  }
  const out=Buffer.concat(chunks);
  if(out.length>4*1024*1024)throw Error('Pack index exceeds fixture transfer limit');
  return out;
}
if(require.main===module)fs.writeFileSync(process.argv[3],startupRanges(fs.readFileSync(process.argv[2])));
module.exports=startupRanges;
