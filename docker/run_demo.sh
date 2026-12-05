#!/bin/bash
# OpenSwarm replication demo (headless, no robot):
#  1. cross-compile the upstream MPLAB X project (configuration XC16_dsPIC30F6014A)
#     with XC16 v1.33 and report its program/data memory usage;
#  2. cross-compile docker/demo_events.c (kernel + 3 processes + user event)
#     against the same OS sources;
#  3. run the demo firmware on the MPLAB X dsPIC30F6014A simulator (mdb, SIM)
#     and check that preemptive scheduling and event delivery happened.
set -uo pipefail
SRC=${SRC:-/src}; OUT=${OUT:-/work/out}; SIM_MS=${SIM_MS:-30000}
mkdir -p "$OUT"
fail() { echo "[demo] $*"; echo "[demo] RESULT: FAIL"; exit 1; }

echo "[demo] === 1. upstream project build (main.c) ==="
"$SRC/docker/build_firmware.sh" "$SRC" "$OUT" upstream > "$OUT/upstream.build.log" 2>&1 \
  || { tail -30 "$OUT/upstream.build.log"; fail "upstream build failed"; }
grep -E "warning|error" "$OUT/upstream.build.log" | wc -l | xargs echo "[demo] upstream compiler warnings:"
grep -E "Total (program|data) memory|Maximum dynamic" "$OUT/upstream.mem.txt" | sed 's/^ */[demo]   upstream -O0 /' 

echo "[demo] === 2. demo firmware build (docker/demo_events.c) ==="
# The IR communication layer (SYS_COMMUNICATION_USED, hard-coded in os/system.h)
# calibrates the proximity channel inside Sys_Start_Kernel(): it busy-waits for
# 2x2048 proximity ADC rounds and a full robot turn (motor steps). Without the
# robot's IR sensors this never completes, so the simulated build uses a copy
# of the sources with that one #define commented out (upstream files untouched).
rm -rf /work/src_sim && cp -r "$SRC" /work/src_sim
sed -i 's|^#define SYS_COMMUNICATION_USED|//#define SYS_COMMUNICATION_USED|' /work/src_sim/os/system.h
grep -n "SYS_COMMUNICATION_USED" /work/src_sim/os/system.h | head -1 | sed 's/^/[demo] sim config: system.h:/'
"$SRC/docker/build_firmware.sh" /work/src_sim "$OUT" demo /work/src_sim/docker/demo_events.c > "$OUT/demo.build.log" 2>&1 \
  || { tail -30 "$OUT/demo.build.log"; fail "demo build failed"; }
grep -E "Total (program|data) memory|Maximum dynamic" "$OUT/demo.mem.txt" | sed 's/^ */[demo]   demo -O0 /' 

echo "[demo] === 3. footprint of OpenSwarm sources (os/ objects only) ==="
echo "[demo] (a) project settings, -O0:"
"$SRC/docker/footprint.sh" "$OUT/obj_upstream"
echo "[demo] (b) compile-only at -O1 (highest level XC16 Free mode allows; -Os/-O2 are licence-restricted)."
echo "[demo]     os/platform/e-puck/process_Management_HDI.c (context-switch inline asm) does not assemble"
echo "[demo]     above -O0 ('mov [w8+6],SPLIM'), so it is missing from the os sum below; link is skipped."
( KEEP_GOING=1 OPT=-O1 "$SRC/docker/build_firmware.sh" "$SRC" "$OUT" upstream_O1 > "$OUT/upstream_O1.build.log" 2>&1 ) || true
grep "FAILED" "$OUT/upstream_O1.build.log" | sed "s/^/[demo]     /"
"$SRC/docker/footprint.sh" "$OUT/obj_upstream_O1" | grep -v "main:"

echo "[demo] === 4. simulate demo firmware on dsPIC30F6014A (MPLAB SIM, ${SIM_MS} ms wall) ==="
VARS="kernel_started n_processes start_ok proc_a_loops proc_b_loops main_loops events_sent events_handled payload_sent payload_recv demo_done"
{
  echo "device dsPIC30F6014A"
  echo "hwtool SIM"
  echo "program $OUT/demo.elf"
  echo "run"
  echo "sleep $SIM_MS"
  echo "halt"
  for v in $VARS; do echo "print $v"; done
  echo "quit"
} > "$OUT/sim.mdb"
timeout 600 "$MDB" "$OUT/sim.mdb" > "$OUT/sim.log" 2>&1
echo "[demo] mdb exit code $?"
grep -vE "^\s*$|WARNING: An illegal|^>" "$OUT/sim.log" | tail -40

val() { grep -A1 -E "^>?$1=" "$OUT/sim.log" | tail -1 | tr -d " \r"; }
declare -A V
for v in $VARS; do V[$v]=$(val $v); echo "[demo] $v = ${V[$v]:-?}"; done
ok=1
[ "${V[start_ok]:-0}" = "3" ] || ok=0
for v in proc_a_loops proc_b_loops main_loops events_sent; do [ "${V[$v]:-0}" -gt 0 ] 2>/dev/null || ok=0; done
[ -n "${V[events_handled]:-}" ] && [ "${V[events_handled]}" = "${V[events_sent]}" ] || ok=0
[ -n "${V[payload_recv]:-}" ] && [ "${V[payload_recv]}" = "${V[payload_sent]}" ] || ok=0
if [ $ok = 1 ]; then
  echo "[demo] scheduler: 3 processes all made progress (preemptive round-robin); events: ${V[events_handled]}/${V[events_sent]} delivered, payload sum ${V[payload_recv]}"
  echo "[demo] RESULT: PASS"
else
  echo "[demo] RESULT: FAIL"; exit 1
fi
