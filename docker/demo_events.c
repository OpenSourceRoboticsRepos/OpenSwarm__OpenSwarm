/*
 * Replication demo (not upstream): exercises the OpenSwarm kernel on the
 * MPLAB X dsPIC30F6014A simulator.
 *
 *  - main() initialises and starts the kernel (round-robin preemptive
 *    scheduler driven by Timer1) and then acts as the "system" process.
 *  - Two additional processes are started with Sys_Start_Process().
 *    Process A increments a counter and periodically emits USER_EVENT
 *    with Sys_Send_IntEvent().
 *  - An event handler subscribed with Sys_Subscribe_to_Event() counts the
 *    events it receives and sums the payloads.
 *  - Process B increments its own counter (it never yields: it only gets
 *    CPU time if preemptive scheduling works).
 *
 * After the simulator runs for a while, the counters are read with mdb.
 * Expected: all of proc_a_loops, proc_b_loops, main_loops > 0,
 * events_sent > 0 and events_handled == events_sent (payload sums equal).
 */
#include <stdint.h>
#include <stdbool.h>

#include "os/system.h"
#include "os/memory.h"
#include "os/interrupts.h"
#include "os/events/events.h"
#include "os/processes/process_Management.h"

#define USER_EVENT 0x30

volatile uint32_t proc_a_loops = 0;
volatile uint32_t proc_b_loops = 0;
volatile uint32_t main_loops   = 0;
volatile uint16_t events_sent    = 0;
volatile uint16_t events_handled = 0;
volatile uint32_t payload_sent   = 0;
volatile uint32_t payload_recv   = 0;
volatile uint16_t start_ok       = 0;
volatile uint16_t demo_done      = 0;
volatile uint16_t kernel_started = 0;
volatile uint16_t n_processes    = 0;

/* Same workaround as upstream main_thread.c: the kernel can leave the CPU
 * interrupt priority (SR.IPL / CORCON.IPL3) raised after a context switch or
 * an event, which would block the Timer1 scheduler tick. Optional: compile
 * with -DNO_IPL_FIX to see the effect. */
static inline void ipl_fix(void) {
#ifndef NO_IPL_FIX
    if (SR & 0x00E0) { SRbits.IPL = 0; }
    if (CORCON & 0x08) { CORCONbits.IPL3 = 0; }
#endif
}

static bool user_handler(uint eventID, sys_event_data *data, void *user) {
    (void)user;
    if (eventID == USER_EVENT && data != 0 && data->value != 0) {
        events_handled++;
        payload_recv += *((uint *)data->value);
    }
    return true;
}

static void process_a(void) {
    while (true) {
        ipl_fix();
        proc_a_loops++;
        n_processes = Sys_Get_Number_Processes();
        if ((proc_a_loops & 0x3FF) == 0 && events_sent < 50) {
            uint v = (uint)(events_sent + 1);
            if (Sys_Send_IntEvent(USER_EVENT, v)) {
                events_sent++;
                payload_sent += v;
            }
        }
    }
}

static void process_b(void) {
    while (true) {
        ipl_fix();
        proc_b_loops++;
    }
}

int16_t main(void) {
    Sys_Init_Kernel();

    Sys_Register_Event(USER_EVENT);
    Sys_Subscribe_to_Event(USER_EVENT, user_handler, 0, 0);

    start_ok  = Sys_Start_Process(process_a) ? 1 : 0;
    start_ok += Sys_Start_Process(process_b) ? 2 : 0;

    Sys_Start_Kernel();
    kernel_started = 1;

    while (true) {
        ipl_fix();
        main_loops++;
        if (events_sent >= 50 && proc_b_loops > 0) {
            demo_done = 1;
            __builtin_nop();
        }
    }
    return 0;
}
