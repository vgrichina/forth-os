\ fetch.fth: what phone/models.fth needs in the house of the network
: JOIN-TALK ( -- ) ONLINE? 0= IF CHOOSE THEN ;
: JOIN-PAGE ( -- ) ['] JOIN-TALK ON-GLASS ;
\ GET for a program: after HTTP[ and +HEAD, but it follows redirects, so only lines that every host may see, as Range
: GET-ON   ( xt -- ok? ) ON-PIECE !  0 SENT-BODY# !  ['] GETTING ASK-LIMIT @ GUARDED  WHY NIP 0= ;
