# CLAUDE.md

## What this is
OpenSwarm (Trenkwalder et al., IROS 2016): a small event-driven, preemptive
embedded operating system for miniature robots, deployed on the e-puck
(Microchip dsPIC30F6014A, 16-bit, 8 KB RAM, 144 KB flash). Written in C
(plus one dsPIC assembly file from the e-puck library). The paper reports a
footprint of about 1 kB RAM and 12 kB ROM.

## Layout
- `os/` - the kernel
  - `processes/` - process management (PCBs, blocking/unblocking on events),
    round-robin scheduler, system timer (Timer1) - `process_Management.c`,
    `scheduler.c`, `system_Timer.c`
  - `events/` - event registration, subscription, (buffered/critical) send
  - `io/`, `platform/e-puck/` - hardware-dependent implementation (HDI):
    context switch (`process_Management_HDI.c`), timers, UART, I2C, ADC,
    motors, camera, proximity, remote control
  - `communication/` - IR-based robot-to-robot communication
  - `system.c/.h` - `Sys_Init_Kernel()`, `Sys_Start_Kernel()`; which I/O
    modules are enabled is selected with `#define SYS_*_USED` in `system.h`
  - `memory.c` - `Sys_Malloc/Free` (heap)
- `extern/platform/e-puck/` - the vendor e-puck library (ports, I2C, camera...)
- `main.c` - current upstream main: a minimal LED test that does not start
  the kernel (it is still linked with all OS sources by the project);
  `main_thread.c` is a stale example (includes non-existent paths).
- `nbproject/configurations.xml` - MPLAB X project, configuration
  `XC16_dsPIC30F6014A` (XC16 1.33, -O0, -g, `-fms-extensions`, heap 4112 B).
  The generated `nbproject/Makefile-*.mk` files are not in the repo.
- `doc/` - Doxygen output and cheat sheet.

## Build (no MPLAB X GUI needed)
`docker/build_firmware.sh <src> <out> <name> [main override]` compiles every
`.c/.s` listed in `configurations.xml` with `xc16-gcc -mcpu=30F6014A` and
links with `p30F6014A.gld`, heap 4112, `--report-mem`; produces `.elf`,
`.hex`, `.map`, `.mem.txt`.

## Docker
- `Dockerfile` (ubuntu:20.04 + i386 libs) downloads and installs, non-interactively,
  XC16 v1.33 (free mode) and MPLAB X v5.50 (for the `mdb` simulator) from
  Microchip's public server. The XC16 BitRock installer deadlocks after
  finishing, hence the `timeout ... || true` + verification.
- `docker/run_demo.sh` (default CMD): builds the upstream project and the
  demo firmware, prints memory usage, footprint of `os/` objects
  (`docker/footprint.sh`), then runs `docker/demo_events.c` on the MPLAB SIM
  dsPIC30F6014A simulator via `mdb` (script generated to `/work/out/sim.mdb`),
  reads the counters and prints `[demo] RESULT: PASS|FAIL`.
- `docker/demo_events.c`: kernel + 2 extra processes (busy loops, never
  yield) + a user event sent by one process and handled by a subscribed
  handler; checks preemption and event delivery.

```
docker build --progress=plain -t osrr/openswarm__openswarm:demo .
docker run --rm --name osrr_openswarm osrr/openswarm__openswarm:demo
```
