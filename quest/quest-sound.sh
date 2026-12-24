#!/bin/bash
# quest-sound.sh - play this Mac's sound in a Meta Quest while it streams. Run it in Terminal BEFORE the VR app:
#
#   cd ~/src/frame-stream && quest/quest-sound.sh
#
# It switches the Mac's sound output to BlackHole 2ch (a silent virtual output), sends what plays there to the OXRSys
# runtime, and puts the old output back when you press Ctrl-C. Start it first: an app picks its output when it starts.
# The Mac's volume, while it runs, sets how loud the Quest gets it.
# The runtime passes the sound on to the Quest over the same link as the picture. That needs headset_audio = true in the
# runtime's oxrsys-runtime.toml (quest-test.sh leaves it set) and the Quest app from quest-test.sh.
# macOS asks once whether Terminal may use the microphone: that is how it guards any sound capture, BlackHole included.
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
DEV="BlackHole 2ch"
BIN=$HOME/.local/share/frame-stream
die(){ echo "quest-sound: $*" >&2; exit 1; }
case ${1:-} in "") ;; -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0;; *) die "unknown option $1 (try --help)";; esac
[ "$(uname -s)" = Darwin ] || die "this runs on the Mac that streams to the Quest"
export PATH=$PATH:/opt/homebrew/bin:/usr/local/bin
[ -z "${SSH_CONNECTION:-}" ] || die "run it in Terminal on the Mac itself: over ssh macOS hands it silence"

if ! command -v sox >/dev/null || [ ! -d /Library/Audio/Plug-Ins/HAL/BlackHole2ch.driver ]; then
  command -v brew >/dev/null || die "needs sox and BlackHole 2ch, and Homebrew to install them (run quest/quest-test.sh first)"
  printf 'Install sox and BlackHole 2ch with Homebrew? (asks for your password) [y/N] '; read -r r </dev/tty || r=n
  case $r in y|Y|yes|YES) ;; *) die "needs both: brew install sox && brew install --cask blackhole-2ch";; esac
  brew install sox && brew install --cask blackhole-2ch || die "the install failed (the lines above say why)"
fi
OUT=$BIN/frame-audio-out; SRC=$HERE/mac/frame-audio-out.swift
if [ ! -x "$OUT" ] || [ "$SRC" -nt "$OUT" ]; then
  mkdir -p "$BIN" && swiftc -O -o "$OUT" "$SRC" || die "could not build frame-audio-out (xcode-select --install)"
fi
"$OUT" has "$DEV" || die "no '$DEV' output yet: restart the Mac once after installing BlackHole"

prev=$("$OUT" get | cut -f1); pipe=""
restore(){
  trap - EXIT INT TERM HUP
  [ -n "$pipe" ] && kill -- "-$pipe" 2>/dev/null   # its whole process group: the capture and the sender
  # Only if it is still ours: you may have picked another output meanwhile.
  if [ "$("$OUT" get | cut -f2)" = "$DEV" ] && [ -n "$prev" ]; then "$OUT" set "$prev"; fi
  echo; echo "quest-sound: stopped; this Mac plays on $("$OUT" get | cut -f2)"
}
trap restore EXIT; trap 'exit 130' INT; trap 'exit 143' TERM HUP
if [ "$("$OUT" get | cut -f2)" = "$DEV" ]; then prev=""; echo "quest-sound: the output was already $DEV; it stays there afterwards"
else "$OUT" set "$DEV" || die "could not switch the sound to $DEV"; fi
echo "quest-sound: this Mac's sound now goes to the Quest, not its speakers. Start the VR app; Ctrl-C here stops it."
set -m   # each capture gets its own process group, so stopping leaves nothing behind
while :; do
  ( sox -q --buffer 1152 -t coreaudio "$DEV" -r 48000 -c 2 -b 32 -e floating-point -L -t raw - \
      | /usr/bin/python3 -u "$HERE/quest/quest-audio-send.py" ) & pipe=$!
  wait "$pipe"
  echo "quest-sound: the capture stopped; starting it again in 1 s" >&2; sleep 1
done
