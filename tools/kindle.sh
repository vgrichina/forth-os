#!/bin/sh
# Independent parent for a short session. Run from RAM beside linux32.
# Pauses only the X server while it runs, never power, network or USB services.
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
pid= timer= saved= xorg= old=
# Runtime only: keep the screen saver off for the session, and remember the
# stock app so it can be asked to paint itself again at the end.
lipc=/usr/bin/lipc-set-prop
context=$(lipc-get-prop com.lab126.appmgrd activeContext 2>/dev/null || true)
restore() {
  trap '' HUP INT TERM
  set +e
  if [ -n "$timer" ]; then kill "$timer" 2>/dev/null; wait "$timer"; fi
  if [ -n "$pid" ]; then kill -KILL "$pid" 2>/dev/null; wait "$pid"; fi
  if [ -n "$saved" ]; then
    dd if="$dir/view" of="$fb" bs=1248 count=1648 conv=notrunc
    "$eips" -f ""
  fi
  [ -n "$xorg" ] && kill -CONT "$xorg"
  case "$context" in
    *app://*) $lipc com.lab126.appmgrd start "app://${context#*app://}" ;;
    *) $lipc com.lab126.appmgrd startdefault 1 ;;
  esac
  sleep 1
  "$eips" -f ""
  [ -n "$old" ] && $lipc com.lab126.powerd preventScreenSaver "$old"
  rm -f "$dir/view"
  rmdir "$dir"
}
trap restore EXIT
trap 'exit 1' HUP INT TERM
old=$(lipc-get-prop com.lab126.powerd preventScreenSaver 2>/dev/null || echo 0)
$lipc com.lab126.powerd preventScreenSaver 1 2>/dev/null || true
# The X server redraws the stock UI into fb0 (clock, status, its own
# repaints) over our page. Pause it for the session. A detached guard
# resumes it even if this shell is killed.
xorg=$(pidof Xorg 2>/dev/null | awk '{print $1}')
if [ -n "$xorg" ]; then
  setsid sh -c "sleep $((seconds + 30)); kill -CONT $xorg" </dev/null >/dev/null 2>&1 &
  kill -STOP "$xorg"
  sleep 1
fi
dd if="$fb" of="$dir/view" bs=1248 count=1648
[ "$(wc -c <"$dir/view")" -eq 2056704 ] || exit 1
saved=yes
./linux32 <<'END' &
KINDLE
END
pid=$!
( trap 'kill $s 2>/dev/null; exit 0' TERM
  sleep "$seconds" & s=$!; wait $s; kill -KILL "$pid" 2>/dev/null ) &
timer=$!
rc=0
wait "$pid" || rc=$?
pid=
exit "$rc"
