#!/bin/bash
# Sum section sizes of the OpenSwarm kernel objects (os/*) vs. external
# e-puck library objects (extern/*) in an object directory built by
# build_firmware.sh. Program memory reported in bytes of the ELF
# (.text/.const = PC units x 1.5 bytes per 24-bit word are NOT applied here;
# xc16-size reports "program" sizes in PC address units / bytes as the
# linker's --report-mem does: 2 PC units = 3 bytes).
OBJ=$1; SIZE=${XC16:-/opt/microchip/xc16/v1.33}/bin/xc16-objdump
for grp in os_ extern_ main; do
  text=0; data=0
  for o in "$OBJ"/${grp}*.o; do
    [ -e "$o" ] || continue
    while read -r name sz; do
      d=$((16#$sz))
      case "$name" in
        .text*|.const*|.isr*|*.handle*) text=$((text+d));;
        .data*|.bss*|.ndata*|.nbss*|.pbss*|.near*) data=$((data+d));;
      esac
    done < <($SIZE -h "$o" | awk '/^ *[0-9]+ /{print $2, $3}')
  done
  echo "[footprint] ${grp%_}: program=$text PC-units (~$((text*3/2)) bytes flash), data=$data bytes RAM (static, excl. heap/stack)"
done
