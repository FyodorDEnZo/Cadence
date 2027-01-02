#!/bin/zsh
# Makes the looks on the website (docs/looks): the list, and a moving preview of any look that hasn't got one.
# Needs ffmpeg.
#
#   scripts/gallery.sh                              after adding or changing a look
#   scripts/gallery.sh --again                      draw every preview afresh
#   scripts/gallery.sh stage [look…]               draw the home page's looks (docs/stage) afresh
#   scripts/gallery.sh choir                        draw the home page's wall of all the looks afresh
#   scripts/gallery.sh accept <submission> <name>   also add a look sent through GitHub, by that GitHub user
set -e
cd "$(dirname "$0")/.."
OUT=$PWD/build/gallery
mkdir -p "$OUT"
SOURCES=(Sources/*.swift(N) Tests/*.swift)
SOURCES=(${SOURCES:#Sources/main.swift})
# Optimised, so the previews run at full speed while they're drawn.
if [[ ! -x "$OUT/CadenceTests" || -n $(find Sources Tests -name '*.swift' -newer "$OUT/CadenceTests") ]]; then
  swiftc -O -wmo -num-threads 6 -D TESTING -swift-version 5 -module-name CadenceTests -target "$(uname -m)-apple-macos14.0" $SOURCES \
    -o "$OUT/CadenceTests" 2> "$OUT/build.log" || { grep -A6 "error:" "$OUT/build.log" || cat "$OUT/build.log"; exit 1; }
fi

HOMES=$(mktemp -d "${TMPDIR:-/tmp}/cadence-gallery.XXXXXX")
trap 'rm -rf "$HOMES"' EXIT
gallery() { mkdir -p "$HOMES/$1"; CFFIXED_USER_HOME="$HOMES/$1" "$OUT/CadenceTests" --gallery "${@:2}"; }

if [[ "$1" == stage ]]; then
  pids=()
  for i in 0 1; do gallery $i stage docs/stage $i 2 "${@:2}" & pids+=($!); done
  for pid in $pids; do wait $pid; done
  gallery 0 cover docs/stage/cover.jpg
  exit
fi
if [[ "$1" == choir ]]; then
  # Ten by ten, with the middle four left out for the Mac: room for 96.
  pids=()
  for i in 0 1 2; do gallery $i choir "$HOMES/choir" $i 3 & pids+=($!); done
  for pid in $pids; do wait $pid; done
  tiles=("$HOMES"/choir/*.mp4)
  [[ ${#tiles} == 96 ]] || { echo "the wall has room for 96 looks, not ${#tiles}"; exit 1; }
  inputs=() shrink="" names="" spots="" k=0
  for ((cell = 0; cell < 100; cell++)); do
    x=$((cell % 10)) y=$((cell / 10))
    (( (x == 4 || x == 5) && (y == 4 || y == 5) )) && continue
    inputs+=(-i "${tiles[$((k * 37 % 96 + 1))]}")  # mixed, the same way each time (stage.js knows the order)
    shrink+="[$k]scale=214:134:flags=lanczos,pad=224:140:5:3:black[t$k];" names+="[t$k]" spots+="${spots:+|}$((x * 224))_$((y * 140))"
    k=$((k + 1))
  done
  ffmpeg -v error -y $inputs -filter_complex "${shrink}${names}xstack=inputs=96:layout=$spots:fill=black[wall]" -map "[wall]" \
    -c:v libx264 -preset slow -crf 27 -g 30 -pix_fmt yuv420p -movflags +faststart docs/stage/choir.mp4
  ffmpeg -v error -y -ss 3.4 -i docs/stage/choir.mp4 -frames:v 1 -q:v 4 docs/stage/choir.jpg
  exit
fi
if [[ "$1" == accept ]]; then
  gallery 0 accept "$2" "$3" community
  shift 3
fi
mkdir -p docs/looks
gallery 0 list docs/looks community
# Each preview takes as long to draw as it does to watch, so several go at once.
PARTS=${PARTS:-4}
pids=()
for ((i = 0; i < PARTS; i++)); do
  gallery $i draw docs/looks community $i $PARTS "$@" &
  pids+=($!)
done
for pid in $pids; do wait $pid; done
