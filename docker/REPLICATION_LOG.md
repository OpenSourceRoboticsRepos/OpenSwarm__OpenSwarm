---
venue: IROS
year: 2016
repo: OpenSwarm__OpenSwarm
url: https://github.com/OpenSwarm/OpenSwarm
commit: 6f4a701
paper: "OpenSwarm: An event-driven embedded operating system for miniature robots"
languages: C (dsPIC30F, Microchip XC16), dsPIC assembly
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/build_firmware.sh, docker/run_demo.sh, docker/footprint.sh, docker/demo_events.c
base_image: ubuntu:20.04 (+ i386 libs, XC16 v1.33 free, MPLAB X v5.50 mdb)
gpu_required: "no"
data: none
demo: cross-compile the MPLAB X project with XC16 1.33 and report memory use; build a kernel demo (3 preemptive processes + user event) and run it headless on the MPLAB SIM dsPIC30F6014A simulator via mdb
run_command: docker build --progress=plain -t osrr/openswarm__openswarm:demo . && docker run --rm --name osrr_openswarm osrr/openswarm__openswarm:demo
result: success
result_detail: "firmware builds (49 files; 38172 B flash, 5846 B RAM incl. 4112 B heap); OS objects ~21.9 kB flash at -O0 (~14.3 kB at -O1), 1152 B static RAM vs paper ~12 kB ROM/~1 kB RAM; simulated: 3 processes preempted round-robin, 50/50 events delivered, PASS"
fixes: XC16 BitRock installer deadlocks after "Installation completed" -> run under timeout and verify; generated nbproject makefiles absent -> own build script reading configurations.xml; IR comm calibration (SYS_COMMUNICATION_USED) busy-waits for robot sensors/motors -> disabled in a sim-only source copy; SR/CORCON IPL left raised blocks scheduler tick -> upstream main_thread.c IPL-reset workaround used in demo loops
image_size: 4.97 GB
build_minutes: 10
work_minutes: 45
date: "2026-12-05"
---

## Summary
OpenSwarm is a tiny event-driven preemptive OS for the e-puck robot
(dsPIC30F6014A). The robot is not available, but the whole toolchain is free
and installable non-interactively: Microchip XC16 v1.33 (exactly the version
named in `nbproject/configurations.xml`, Free mode, no licence key) and MPLAB X
v5.50, whose command-line debugger `mdb` includes the MPLAB SIM instruction-set
simulator for dsPIC30F6014A. The Docker image cross-compiles the upstream
project, reports its memory footprint, builds a small kernel demo
(`docker/demo_events.c`) against the same OS sources and runs it on the
simulator; the counters read back from simulated RAM show preemptive
round-robin scheduling of three processes and correct event delivery.

## Repository
- `os/` kernel: process management + context switch (inline asm, `platform/e-puck/process_Management_HDI.c`), round-robin scheduler on Timer1, events (register/subscribe/send), memory (heap), I/O HDI (UART, I2C, ADC, motors, camera, proximity, remote), IR communication layer.
- `extern/platform/e-puck/` vendor e-puck library. `main.c` at HEAD is only an LED test (does not start the kernel), `main_thread.c` is a stale example (includes non-existent `os/io/e-puck/proximity.h`).
- MPLAB X project `nbproject/` (configuration `XC16_dsPIC30F6014A`, XC16 1.33, -O0, heap 4112). The generated `nbproject/Makefile-*.mk` are not tracked, so `make` cannot be used directly.
- No Dockerfile, no tests.

## Steps
1. Checked Microchip downloads: `xc16-v1.33-full-install-linux-installer.run` (94 MB) and `MPLABX-v5.50-linux-installer.tar` (593 MB) are public under `ww1.microchip.com/downloads/en/DeviceDoc/` (v6.05+ return 403 there).
2. XC16 1.33 is a 32-bit BitRock installer; `--mode unattended --netservername localhost` installs fine (needs `libc6:i386`), logs "Installation completed", then deadlocks on a futex. Dockerfile runs it under `timeout 400 ... || true` and verifies `xc16-gcc --version` (`elf-gcc 4.5.1 (XC16, Microchip v1.33)`).
3. MPLAB X 5.50: `--nox11 -- --unattendedmodeui none --mode unattended --16bitmcu 1 ...` installs in ~35 s; only `mdb.sh` is used.
4. `docker/build_firmware.sh` takes the 49 `.c/.s` files from `configurations.xml` and replicates the project options. First link failed (`opening output file p30F6014A.gld.00: Read-only file system`, the linker preprocesses the script in the cwd) -> link from the output dir. Upstream builds with 5 warnings (deprecated `_FOSC` style config macros, nested comment).
5. Demo firmware on SIM, first try: two processes ran, but `main` never returned from `Sys_Start_Kernel()`. Breakpoints in `system.c` showed it hanging in `Sys_Start_Communication()` -> `Sys_Start_ChannelCalibration()` (`channel.c`), which busy-waits for 2x2048 proximity-ADC rounds and a full robot turn of the stepper motors; `current_situation` stayed `dark_stationary` after 30 s. That needs the robot, so the sim build uses a copy of the sources with `#define SYS_COMMUNICATION_USED` commented out in `os/system.h` (upstream file untouched).
6. Second try: main ran ~18k iterations, then only process A ran; process B never ran. A sends events; afterwards the Timer1 tick no longer preempted. Upstream `main_thread.c` contains exactly the workaround (`if(SR & 0x00E0) SRbits.IPL = 0; if(CORCON & 0x08) CORCONbits.IPL3 = 0;` in the loop) -> applied in all demo loops (`-DNO_IPL_FIX` disables it). After that all three processes progress.
7. Footprint: added `docker/footprint.sh` (sums section sizes of `os/*` vs `extern/*` objects; PC units x 1.5 = bytes, cross-checked against the map). Tried size optimisation: XC16 Free mode prints "Options have been disabled due to restricted license" for -Os; with -O1 (allowed) the context-switch inline asm in `process_Management_HDI.c` fails to assemble (`Invalid operands specified ('mov [w8+6],SPLIM')`), so only -O0 links; the -O1 number is compile-only, without that file.

## Result
```
[demo]   upstream -O0 Total program memory used (bytes):         0x951c  (38172) 25%
[demo]   upstream -O0 Total data memory used (bytes):         0x16d6  (5846) 71%
[demo]   demo -O0 Total program memory used (bytes):         0x96d8  (38616) 26%
[demo] (a) project settings, -O0:
[footprint] os: program=14618 PC-units (~21927 bytes flash), data=1152 bytes RAM (static, excl. heap/stack)
[footprint] extern: program=8876 PC-units (~13314 bytes flash), data=574 bytes RAM (static, excl. heap/stack)
[demo] (b) compile-only at -O1 ...
[demo]     [build] FAILED os/platform/e-puck/process_Management_HDI.c
[footprint] os: program=9506 PC-units (~14259 bytes flash), data=1152 bytes RAM (static, excl. heap/stack)
[demo] === 4. simulate demo firmware on dsPIC30F6014A (MPLAB SIM, 30000 ms wall) ===
[demo] kernel_started = 1
[demo] n_processes = 3
[demo] start_ok = 3
[demo] proc_a_loops = 75349
[demo] proc_b_loops = 1217524
[demo] main_loops = 521465
[demo] events_sent = 50
[demo] events_handled = 50
[demo] payload_sent = 1275
[demo] payload_recv = 1275
[demo] demo_done = 1
[demo] scheduler: 3 processes all made progress (preemptive round-robin); events: 50/50 delivered, payload sum 1275
[demo] RESULT: PASS
```
Paper (abstract): about 1 kB RAM and 12 kB ROM. Measured static RAM of the
OS objects is 1152 B (excluding the 4112 B heap the project reserves for
processes/events, and the stack), which matches. Flash for `os/` is ~21.9 kB
at the project's -O0 setting and ~14.3 kB at -O1 (one file missing), with
all I/O modules and the communication layer included; that is larger than 12 kB but
plausible for a kernel-only configuration with optimisation.
Total run time of the container is ~1 m 50 s.

## How to reproduce
```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/OpenSwarm__OpenSwarm.git
cd OpenSwarm__OpenSwarm
docker build --progress=plain -t osrr/openswarm__openswarm:demo .
docker run --rm --name osrr_openswarm osrr/openswarm__openswarm:demo
# longer simulation: -e SIM_MS=60000 ; artefacts: -v $PWD/out:/work/out
```

## Limitations / notes

- **Not published to GHCR:** the image contains Microchip's XC16 compiler and MPLAB X (freeware, but their licenses do not grant redistribution), so the fork gets no image-build workflow; build the image locally with the Dockerfile, which downloads them from Microchip.
- No robot: motors, IR sensors, camera, Bluetooth and the IR robot-to-robot communication are not exercised; the communication layer is disabled in the simulated build because its calibration waits for real sensor/motor activity.
- The simulator run is in wall-clock time (`mdb sleep`), so loop counts vary between runs; the pass check uses only relations (all > 0, events handled == sent, payload sums equal).
- The paper's timing numbers (context switch / event latency) were not measured; mdb's stopwatch could be used for cycle counts but this was not done.
- Footprint numbers are from XC16 1.33 Free mode at -O0 (project setting); the paper's numbers were presumably obtained with a different configuration/optimisation; -O1+ breaks the context-switch inline asm with this compiler version.
- The kernel needs the SR/CORCON IPL reset in application loops (as upstream `main_thread.c` does); without it the scheduler stops preempting after event sending in the simulator.
- Image is 4.97 GB (MPLAB X install is most of it). The XC16 layer always waits ~400 s because of the installer deadlock.
