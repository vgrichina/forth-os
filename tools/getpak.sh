#!/bin/sh
# Fetch id's shareware release of Quake 1.06 and take PAK0.PAK out of it, unmodified, to
# build/quake/pak0.pak, unless it is there. resource.1 is an LHA archive, which bsdtar
# (tar on a Mac) reads. With -ref also id's source, GPL 2, to build/quake/ref.
cd "$(dirname "$0")/.." && mkdir -p build/quake/dl/x && cd build/quake || exit 1
md5of() { (md5 -q "$1" || md5sum "$1" | cut -d' ' -f1) 2>/dev/null; }
if [ "$1" = -ref ] && [ ! -d ref/Quake-master ]; then
  mkdir -p ref && curl -fsSL https://codeload.github.com/id-Software/Quake/tar.gz/refs/heads/master | tar xzf - -C ref || exit 1
fi
ok() { [ "$(md5of "$1")" = 5906e5998fc3d896ddaf5e6a62e03abb ]; }      # as Debian's game-data-packager has it
ok pak0.pak && exit 0
zip=dl/quake106.zip
for from in https://www.gamers.org/pub/idgames2/idstuff/quake https://ftp.gwdg.de/pub/misc/ftp.idsoftware.com/idstuff/quake; do
  [ "$(md5of $zip)" = 8cee4d03ee092909fdb6a4f84f0c1357 ] || curl -fsSL -o $zip $from/quake106.zip
done
tar=tar; command -v bsdtar >/dev/null && tar=bsdtar
unzip -qo $zip resource.1 -d dl/x && $tar xOf dl/x/resource.1 ID1/PAK0.PAK > dl/pak0.tmp && rm dl/x/resource.1
ok dl/pak0.tmp || { echo "wrong PAK" >&2; exit 1; }
mv dl/pak0.tmp pak0.pak
