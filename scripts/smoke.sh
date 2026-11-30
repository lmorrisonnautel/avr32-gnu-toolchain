#!/bin/sh
# Compile a trivial UC3 program with the bare-metal toolchain.
set -eu

avr32-gcc --version
avr32-g++ --version
avr32-as --version
avr32-ld --version
avr32-gcc -dumpmachine

printf '%s\n' 'int main(void){return 0;}' > /tmp/uc3.c
avr32-gcc -mpart=uc3a0512 -O2 -ffunction-sections -fdata-sections /tmp/uc3.c -o /tmp/uc3.elf
avr32-size /tmp/uc3.elf

printf '%s\n' '#include <avr32/io.h>' 'int main(void){return 0;}' > /tmp/io.c
avr32-gcc -mpart=uc3a0512 -c /tmp/io.c -o /tmp/io.o

printf '%s\n' 'int main(){return 0;}' > /tmp/uc3.cpp
avr32-g++ -mpart=uc3a0512 -O2 /tmp/uc3.cpp -o /tmp/uc3-cxx.elf
avr32-size /tmp/uc3-cxx.elf

rm -f /tmp/uc3.c /tmp/uc3.cpp /tmp/uc3.elf /tmp/uc3-cxx.elf /tmp/io.c /tmp/io.o
echo "smoke test ok"
