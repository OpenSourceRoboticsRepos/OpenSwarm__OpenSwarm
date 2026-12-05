#!/bin/bash
# Cross-compile OpenSwarm for the e-puck (dsPIC30F6014A) with Microchip XC16,
# replicating the MPLAB X configuration "XC16_dsPIC30F6014A"
# (nbproject/configurations.xml: -O0, -g, -Wall, -fms-extensions, heap 4112 B,
#  ELF output). The source list is taken from configurations.xml itself.
#
# usage: build_firmware.sh <src_dir> <out_dir> <name> [main.c override]
#   builds <out_dir>/<name>.elf/.hex/.map using the project's file list;
#   if a 4th argument is given it replaces main.c (used for the demo).
set -euo pipefail
SRC=${1:-/src}; OUT=${2:-/work/out}; NAME=${3:-openswarm}; MAIN=${4:-}
XC16=${XC16:-/opt/microchip/xc16/v1.33}
CC=$XC16/bin/xc16-gcc
MCPU=30F6014A
OPT=${OPT:--O0}
CFLAGS="-mcpu=$MCPU -omf=elf -g $OPT -Wall -fms-extensions -msmart-io=1 -msfr-warn=on"
mkdir -p "$OUT/obj_$NAME"
cd "$SRC"
mapfile -t FILES < <(grep -o '<itemPath>[^<]*\.[cs]</itemPath>' nbproject/configurations.xml \
                       | sed 's#<itemPath>\(.*\)</itemPath>#\1#')
OBJS=()
for f in "${FILES[@]}"; do
  src="$f"
  if [ "$f" = "main.c" ] && [ -n "$MAIN" ]; then src="$MAIN"; fi
  o="$OUT/obj_$NAME/$(echo "$f" | tr '/' '_').o"
  case "$f" in
    *.c) $CC $CFLAGS -I"$SRC" -c "$src" -o "$o" || { [ -n "${KEEP_GOING:-}" ] && { echo "[build] FAILED $f"; continue; }; exit 1; } ;;
    *.s) $CC -mcpu=$MCPU -omf=elf -c "$src" -o "$o" -Wa,-g ;;
  esac
  OBJS+=("$o")
done
cd "$OUT"
echo "[build] compiled ${#OBJS[@]} files for $NAME"
$CC -mcpu=$MCPU -omf=elf -o "$OUT/$NAME.elf" "${OBJS[@]}" \
  -Wl,--script=p30F6014A.gld,--heap=4112,--stackguard=16,--check-sections,--data-init,--pack-data,--handles,--isr,--no-gc-sections,--fill-upper=0,--stackguard=16,--no-force-link,--smart-io,-Map="$OUT/$NAME.map",--report-mem \
  | tee "$OUT/$NAME.mem.txt"
$XC16/bin/xc16-bin2hex "$OUT/$NAME.elf" -a -omf=elf
echo "[build] $OUT/$NAME.elf $OUT/$NAME.hex"
