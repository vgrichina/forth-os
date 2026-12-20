\ nativejs.fth: what native.fth has in machine code, in JavaScript
HEX 55 CONSTANT EVERY  -40080FFF CONSTANT NOWHERE
CODE MIX a b -- Math.imul(a^b>>3,a^b>>3) ;
CODE CLZ a -- Math.clz32(a) ;
CODE MYF* a b -- Number(BigInt(a)*BigInt(b)>>16n&0xFFFFFFFFn) ;
CODE MY/ a b -- b?a/b:0 ;
CODE 2W@ a -- D.getInt16(a,true) ;
CODE SUM3 a b c -- a+b+c ;
: #PIECE BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE 2DROP REPEAT 2DROP ;   \ there are none here
