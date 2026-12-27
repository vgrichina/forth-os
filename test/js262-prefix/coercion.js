"use strict";
const log=[];
const receiver={toString(){log.push("receiver");return "abcd";}};
const needle={
  get [Symbol.match](){log.push("match");return false;},
  toString(){log.push("needle");return "bc";}
};
const from={valueOf(){log.push("from");return 1;}};
print(String.prototype.startsWith.call(receiver,needle,from),log.join("/"));
const r=/ab/;
try{"abc".startsWith(r);}catch(e){print(e.name);}
r[Symbol.match]=false;
print("abc".startsWith(r),new String("abc").startsWith("b",1));
print("abc".startsWith("",Infinity),"abc".startsWith("a",undefined),"abc".startsWith("b",1));
print("ab\u20ac".startsWith("ab"),"ab\u20ac".startsWith("ab\u20ac"),"ab".startsWith("ab\u20ac"));
const rope=("ab".repeat(64)+"\u20ac").slice(0,-1)+"c";
print(rope.startsWith("abab"),rope.startsWith("c",128),rope.startsWith("\u20ac",128));
const wideLatin="a\u0100".slice(0,1), wide="x\u0100y";
print(wideLatin.startsWith("a"),"abc".startsWith(wideLatin),wide.startsWith(wide),"a".startsWith(wide));
print("abcd".startsWith(""),"a".repeat(32).startsWith("a".repeat(32)),"a".repeat(33).startsWith("a".repeat(33)));
const original=String.prototype.startsWith;
try {
  String.prototype.startsWith=function(){return this+"--";};
  print("x".startsWith("y"));
} finally {String.prototype.startsWith=original;}
