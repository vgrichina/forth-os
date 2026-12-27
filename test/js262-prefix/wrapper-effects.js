"use strict";
const state={pending:0,observe:null};
let applied, saved;
const events=[];
const cue=0x00310002;
function observer(o,body,self,args) {
  events.push("observe:"+o.name);
  saved=args;
  if(typeof gc==="function")gc();
  return Reflect.apply(body,self,args);
}
function make(name,body) {
  return function(...args) {
    state.pending=(state.pending||0)+1;
    const epoch=state.observe;
    const marked=((!["slot_open","slot_note","slot_range","slot_flush","slot_merge","slot_late"].includes(name)
      && !name.startsWith("area_")) || (name==="slot_range" && args[0]>=0x00310001 && args[0]<=0x00310100));
    try {
      const val=epoch ? observer(epoch,body,this,args) : body.apply(this,args);
      if(val && typeof val.then==="function")val.then(()=>{state.pending--;},()=>{state.pending--;});
      else state.pending--;
      return val;
    } catch(error) {state.pending--;throw error;}
  };
}
function step(n){events.push("body:"+this.label+":"+n);return n&15;}
const raw=make("slot_range",step);
const receiver={label:"r",raw};
for(let i=0;i<4;i++)receiver.raw(cue);
Object.defineProperty(step,"apply",{configurable:true,get(){
  events.push("apply");
  if(typeof gc==="function")gc();
  return function(self,args){applied=args;return Reflect.apply(this,self,args);};
}});
receiver.raw(9);
delete step.apply;
state.observe={name:"epoch"};
receiver.raw(3);
state.observe=null;
const thenable=make("area_other",()=>({then(f){events.push("then");f();}}));
thenable();
const wrong=make("a_other",()=>{throw "boom";});
try {wrong();} catch(e) {events.push(e);}
const before=Array.prototype.includes;
try {
  Array.prototype.includes=function(k){events.push("lookup:"+k);return true;};
  receiver.raw(2);
} finally {Array.prototype.includes=before;}
print(events.join(","),state.pending,applied[0],saved[0]);
