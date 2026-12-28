// Pointer dispatch and listener ordering in an isolated browser page.
module.exports = ({ add, say, hex }) => {
  const html = hex(add('<!doctype html><body style="margin:0"><div id=old><button id=finger style="display:block;width:120px;height:100px" onclick="window.eventTrace.push(\'inline\');return false">test</button></div><div id=newParent></div>'));
  const listeners = hex(add(`(() => {
    window.eventTrace=[];
    const n=document.getElementById("finger"), p=n.parentNode, trace=eventTrace;
    const aborted=new AbortController(), a=new AbortController();
    aborted.abort();
    function removed(){trace.push("removed")}
    function late(){trace.push("late")}
    let valid=true;
    p.addEventListener("click", e=>{
      trace.push("capture");
      valid=valid && e.eventPhase===1 && e.currentTarget===p && e.composedPath()[0]===n;
      n.addEventListener("click",late);
    },{capture:true,once:true});
    n.addEventListener("click",()=>{trace.push("first");n.removeEventListener("click",removed);a.abort();},{once:true});
    n.addEventListener("click",removed);
    n.addEventListener("click",()=>trace.push("aborted"),{signal:a.signal});
    n.addEventListener("click",()=>trace.push("already-aborted"),{signal:aborted.signal});
    n.addEventListener("click",e=>{
      valid=valid && window.event===e && e.currentTarget===n && e.eventPhase===2;
      trace.push("target");
      n.dispatchEvent(new Event("inner"));
      valid=valid && window.event===e;
    });
    n.addEventListener("inner",{handleEvent(){trace.push("inner")}});
    p.addEventListener("click",()=>trace.push("bubble"));
    const first=new Event("click",{bubbles:true,cancelable:true});
    valid=valid && !n.dispatchEvent(first) && first.defaultPrevented && first.currentTarget===null && first.composedPath().length===0;
    if(trace.join()!=="capture,inline,first,target,inner,late,bubble")return false;
    trace.length=0;
    n.onclick=()=>{trace.push("property");return false};
    n.setAttribute("onclick","window.eventTrace.push('replaced-inline')");
    valid=valid && !n.dispatchEvent(new Event("click",{cancelable:true}));
    if(trace.join()!=="target,inner,late,property")return false;
    trace.length=0;
    n.onclick=null;
    n.addEventListener("click",e=>e.preventDefault(),{passive:true});
    valid=valid && n.dispatchEvent(new Event("click",{bubbles:true,cancelable:true}));
    return valid && trace.join()==="target,inner,late,bubble";
  })()`));
  say(`PAGE-BOX PB ! ${html} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${listeners} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1$/, 'dispatch preserves inline and property handlers, listener snapshots, abort, once and passive');
  const input = hex(add(`(() => {
    const n=document.getElementById("finger"), old=n.parentNode, p=document.getElementById("newParent");
    window.inputTrace=[];
    old.addEventListener("pointerenter",()=>inputTrace.push("old path"),true);
    n.addEventListener("pointerover",e=>{
      inputTrace.push("over");
      p.appendChild(n);
      p.addEventListener("pointerenter",e=>inputTrace.push(e.isTrusted?"enter":"untrusted"),{capture:true});
      n.addEventListener("pointerdown",()=>inputTrace.push("down"),{once:true});
    },{once:true});
    n.setAttribute("onpointerdown","window.inputTrace.push('inline-down')");
    n.addEventListener("touchstart",e=>{
      const t=e.changedTouches[0];
      if(e.isTrusted && t.target===n && t.clientX===10 && e.touches.length===1 && e.targetTouches.length===1)inputTrace.push("touchstart");
    });
    n.addEventListener("pointerup",e=>{if(e.isTrusted && e.target===n && e.buttons===0)inputTrace.push("up")});
    n.setAttribute("ontouchend","window.inputTrace.push('inline-end')");
    return true;
  })()`));
  const verify = hex(add(`inputTrace.join()==="over,enter,inline-down,down,touchstart,up,inline-end"`));
  say(`PAGE-BOX PB ! ${html} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${input} FILE# PB @ SCRIPT> . 0 0 0 PB @ INPUT> .`,
    /^-1 -1\s+true\s+-1 -1$/, 'install trusted input listeners and inline handlers');
  say(`A A 1 PB @ INPUT> . A A 3 PB @ INPUT> . ${verify} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
    /^-1 -1\s+true\s+-1$/, 'trusted touch sees a new event path and handlers installed by pointerover');

  const canvas = hex(add('<!doctype html><body style="margin:0"><div><div><canvas width="200" height="150"></canvas></div></div>'));
  const changes = hex(add(`(() => {
    window.inputTrace=[];
    const c=document.querySelector("canvas"), p=c.parentNode;
    p.setAttribute("onpointerenter","window.inputTrace.push('bad-bubble')");
    c.addEventListener("pointerenter", e=>{
      inputTrace.push("enter");
      c.setAttribute("onpointerdown","window.inputTrace.push('down')");
      p.setAttribute("ontouchstart","window.inputTrace.push('start')");
      window.addEventListener("touchend",()=>inputTrace.push("end"),{once:true});
    },{once:true});
    c.addEventListener("pointerup",()=>{
      p.removeAttribute("ontouchstart");
      c.removeAttribute("onpointerdown");
    });
    return true;
  })()`));
  const changed = hex(add(`inputTrace.join()==="enter,down,start,end"`));
  say(`PAGE-BOX PB ! ${canvas} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${changes} FILE# PB @ SCRIPT> . 0 0 0 PB @ INPUT> .`,
    /^-1 -1\s+true\s+-1 -1$/, 'install listener and attribute changes on a canvas path');
  say(`A A 1 PB @ INPUT> . A A 3 PB @ INPUT> . A A 1 PB @ INPUT> . A A 3 PB @ INPUT> . ${changed} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
    /^-1 -1 -1 -1\s+true\s+-1$/, 'only reuse listener and attribute checks until a callback can change them');

  const bodyCanvas = hex(add('<!doctype html><body style="margin:0" onload="window.loaded=1" onpointerdown="window.bodyDown=(window.bodyDown||0)+1"><canvas width="200" height="150"></canvas></body>'));
  const bodyCheck = hex(add('window.bodyDown===1'));
  say(`PAGE-BOX PB ! ${bodyCanvas} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . A A 1 PB @ INPUT> . A A 3 PB @ INPUT> . ${bodyCheck} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
    /^-1 -1 -1 -1 -1\s+true\s+-1$/, 'body inline pointer handlers fire once without duplicate path checks');
};
