// Synthetic responses only. Exercise the real URL parser and HTTP header builder.
const {run} = require('./paint.js'), fs = require('fs');
const src = name => fs.readFileSync(name, 'latin1');
const clock = src('forth/clock.fth');
const http = src('web/http.fth');
const part = (a,b) => http.slice(http.indexOf(a),http.indexOf(b,http.indexOf(a)));
const probe = `HEX
: NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: BYTES> MOVE ; : 2SWAP ROT >R ROT R> ;
${src('web/url.fth')}
VARIABLE FIELD VARIABLE FIELD# VARIABLE ANYBODY? VARIABLE RUNNING VARIABLE 'NAV-LOAD VARIABLE CLOCK
: NOW CLOCK @ ;
100 CLOCK ! 7 RUNNING ! 0 ANYBODY? !
${part('8000 CONSTANT HEAD-ROOM',': HEAD-LINE')}
${part(': HAS? ',': MIME ')}
${part('2000 CONSTANT MINE-ROOM',': SENT ')}
${part(': ANSWER-HEAD','\\ --- the two words')}
${part(': METHOD!',': GET-IT')}
: LOAD-PAGE -9 THROW ;
${clock.slice(clock.indexOf(': YMD '),clock.indexOf(': HERE-NOW '))}
${src('phone/web/login.fth')}
VARIABLE ERRORS 0 ERRORS !
: CHECK 0= IF 1 ERRORS +! THEN ;
: SITE URL-PARSE NIP 0= 0= CHECK ;
: INCOMING DUP HEAD# ! HEAD SWAP MOVE HEAD HEAD# @ FOR DUP C@ 7C = IF A OVER C! THEN 1+ NEXT DROP LOGIN-IN ;
: SENT? ASKED ASK-BUF ASK# @ 2SWAP HAS? ;
: NONE S" Cookie:" SENT? 0= CHECK ;
0 S" GET" METHOD! 0 MINE# ! 0 SENT-BODY# !
S" http://example.org/" LOGIN-SITE 0= CHECK
S" https://example.org/" LOGIN-SITE CHECK
' LOGIN-LOAD CATCH -9 = CHECK 'NAV-IN @ 'NAV-OUT @ OR 0= CHECK
' LOGIN-OUT 'NAV-OUT ! 7 LOGIN-TASK !
S" https://example.org/a" SITE NONE
S" Set-Cookie: a=one; Path=/; Secure; HttpOnly; Max-Age=60" INCOMING
S" Cookie: a=one" SENT? CHECK
S" https://example.org:8443/" SITE NONE
S" http://example.org/" SITE NONE
S" https://other.example.org/" SITE NONE
S" Set-Cookie: a=wrong; Secure; Path=/" INCOMING
S" https://example.org/b" SITE
S" Cookie: a=one" SENT? CHECK
-1 ANYBODY? ! NONE 0 ANYBODY? !
8 RUNNING ! NONE 7 RUNNING !
S" Set-Cookie: b=x; Secure; Domain=example.org; Path=/" INCOMING
S" Set-Cookie: b=x; Secure; Path=/secret" INCOMING
S" Set-Cookie: b=x; Path=/" INCOMING
S" Set-Cookie: b=x; Secure; Path=/; SameSite=Strict" INCOMING
S" b=x" SENT? 0= CHECK
13C CLOCK ! NONE
S" Set-Cookie: id=a=b; secure; path=/" INCOMING
S" Cookie: id=a=b" SENT? CHECK
S" Set-Cookie: id=new; Secure; Path=/" INCOMING
S" Cookie: id=new" SENT? CHECK S" id=a=b" SENT? 0= CHECK
S" Set-Cookie: id=; Secure; Path=/; Max-Age=0" INCOMING NONE
S" Set-Cookie: a=first; Secure; Path=/|Set-Cookie: A=second; Secure; Path=/" INCOMING
S" a=first" SENT? CHECK S" A=second" SENT? CHECK
S" Set-Cookie: d=live; Secure; Path=/; Expires=Thu, 01 Jan 1970 00:05:17 GMT" INCOMING
S" d=live" SENT? CHECK 13D CLOCK ! S" d=live" SENT? 0= CHECK
S" Set-Cookie: d=leap; Secure; Path=/; Expires=Thu, 29 Feb 2024 12:34:56 GMT" INCOMING
S" d=leap" SENT? CHECK
S" Set-Cookie: d=bad; Secure; Path=/; Expires=Fri, 29 Feb 2025 12:34:56 GMT" INCOMING
S" d=leap" SENT? CHECK
S" Set-Cookie: d=; Secure; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT" INCOMING
S" d=leap" SENT? 0= CHECK
S" POST" METHOD! NONE
-1 LOGIN-POSTING ! S" Cookie:" SENT? CHECK 0 LOGIN-POSTING !
: COMPLAIN 2DROP -9 THROW ;
${part('CREATE AT-URL',': ANY-HOP')}
${part(': HTTP[', 'VARIABLE ON-LINE')}
VARIABLE FAKE-CODE VARIABLE SENT-TIMES VARIABLE FOLLOWED
: TALK ASKED 1 SENT-TIMES +! FAKE-CODE @ HTTP-CODE ! ;
: REDIRECT? -1 ; : LEAVE-BODY ; : TAKE-BODY ;
: GETTING GET? CHECK SENT-BODY# @ 0= CHECK MINE# @ 0= CHECK 1 FOLLOWED +! ;
VARIABLE NOTE VARIABLE NOTE# VARIABLE PLAIN
: TODAY ; : WEB-ROOM 0 0 ; : ADDRESS! 2DROP ; : WHY 0 0 ; : MIME 0 0 ; : PLAIN? 2DROP 0 ;
: SENDS >R DROP SENT-BODY# ! SENT-BODY ! R> EXECUTE -1 ;
${src('phone/web/formpost.fth').split('VARIABLE PRE-POST')[0]}
0 FOLLOWED ! 0 SENT-TIMES !
: SUBMIT-SAMPLE S" sample=x" FORM-COUNT ! FORM-AT ! S" https://example.org/session" POST-FETCH 2DROP ;
12F FAKE-CODE ! SUBMIT-SAMPLE
SENT-TIMES @ 1 = CHECK FOLLOWED @ 1 = CHECK
: IN-POST ASK-BUF ASK# @ 2SWAP HAS? CHECK ;
S" POST /session HTTP" IN-POST S" Origin: https://example.org" IN-POST
S" Content-Type: application/x-www-form-urlencoded" IN-POST
S" Content-Length: 8" IN-POST S" Cookie: " IN-POST
133 FAKE-CODE ! SUBMIT-SAMPLE
FOLLOWED @ 1 = CHECK SENT-TIMES @ 2 = CHECK
S" https://other.example.org/" POST-ALLOWED? 0= CHECK
S" http://example.org/" POST-ALLOWED? 0= CHECK
S" https://example.org/next" POST-ALLOWED? CHECK
S" GET" METHOD! FORGET-LOGIN NONE
CR ." LOGIN " ERRORS @ . . CR BYE
`;
(async () => {
  for (const cpu of process.argv.slice(2).length ? process.argv.slice(2) : ['js', 'arm']) {
    const out = await run(cpu, 'login', [], probe, Buffer.alloc(4), 15000);
    if (!/LOGIN 0 0 /.test(out)) throw Error(out.slice(-500));
    console.log('ok',cpu,'navigation cookies and form submission');
  }
})().catch(e => { console.error(e); process.exitCode = 1; });
