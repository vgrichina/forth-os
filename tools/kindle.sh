#!/bin/sh
# Independent parent for a short session. Run from RAM beside linux32.
# Never stop the stock UI or change power, network or USB services.
set -eu
cd "$(dirname "$0")"
fb=/dev/fb0
eips=/usr/sbin/eips
seconds=120
[ -x ./linux32 ] && [ -x "$eips" ] && [ -c "$fb" ] || exit 1
# Snapshot the visible plane only. Refuse a storage-backed temporary directory.
ram=$(awk '$3=="tmpfs" && ($2=="/tmp" || $2=="/dev/shm") {print $2; exit}' /proc/mounts)
[ -n "$ram" ] || exit 1
umask 077
dir=$(mktemp -d "$ram/forth.XXXXXX")
pid= timer= saved=
# Runtime only: keep the screen saver off for the session, and remember the
# stock app so it can be asked to paint itself again at the end.
lipc=/usr/bin/lipc-set-prop
context=$(lipc-get-prop com.lab126.appmgrd activeContext 2>/dev/null || true)
old=$(lipc-get-prop com.lab126.powerd preventScreenSaver 2>/dev/null || echo 0)
$lipc com.lab126.powerd preventScreenSaver 1 2>/dev/null || true
restore() {
  trap '' HUP INT TERM
  set +e
  if [ -n "$timer" ]; then kill "$timer" 2>/dev/null; wait "$timer"; fi
  if [ -n "$pid" ]; then kill -KILL "$pid" 2>/dev/null; wait "$pid"; fi
  if [ -n "$saved" ]; then
    dd if="$dir/view" of="$fb" bs=1248 count=1648 conv=notrunc
    "$eips" -f ""
  fi
  case "$context" in
    *app://*) $lipc com.lab126.appmgrd start "app://${context#*app://}" ;;
    *) $lipc com.lab126.appmgrd startdefault 1 ;;
  esac
  sleep 1
  "$eips" -f ""
  $lipc com.lab126.powerd preventScreenSaver "$old"
  rm -f "$dir/view"
  rmdir "$dir"
}
trap restore EXIT
trap 'exit 1' HUP INT TERM
dd if="$fb" of="$dir/view" bs=1248 count=1648
[ "$(wc -c <"$dir/view")" -eq 2056704 ] || exit 1
saved=yes
./linux32 <<'END' &
KINDLE
END
pid=$!
( sleep "$seconds"; kill -KILL "$pid" 2>/dev/null ) &
timer=$!
rc=0
wait "$pid" || rc=$?
pid=
exit "$rc"
