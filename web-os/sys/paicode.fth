\ paicode.fth: the machine code of paint.fth, in JavaScript. PC and phone have their own.
\ Pictures in memory are 640 bytes a row
\ ( a max c -- n ) how many bytes are c; RUN<> are not; RUN< backwards
CODE RUN=   a max c -- n { let n = 0; c &= 255; while (n < max && B[a + n] === c) n++; } ;
CODE RUN<>  a max c -- n { let n = 0; c &= 255; while (n < max && B[a + n] !== c) n++; } ;
CODE RUN<   a max c -- n { let n = 0; c &= 255; while (n < max && B[a - n] === c) n++; } ;
CODE BLT    from to w h -- { for (; h-- > 0; from += 640, to += 640) B.copyWithin(to, from, from + w); } ;
CODE BLT4   from to w h -- { for (; h-- > 0; from += 640, to += 2560) for (let x = 0; x < w; x++)
  for (let y = 0; y < 4; y++) B.fill(B[from + x], to + y * 640 + x * 4, to + y * 640 + x * 4 + 4); } ;   \ each pixel 4 x 4
CODE BOXF   a w h c -- { for (; h-- > 0; a += 640) B.fill(c, a, a + w); } ;
\ copy w x h, but not one colour: from to w h that-colour ink; ink < 0: as it is
CODE MASK   pb -- { let [from,to,w,h,hole,ink] = M.subarray(pb >> 2); hole &= 255;
  for (; h-- > 0; from += 640, to += 640) for (let x = 0; x < w; x++) {
    const c = B[from + x]; if (c !== hole) B[to + x] = ink < 0 ? c : ink; } } ;
