# AVR32 QEMU patches

These patches apply to [flogosec/qemu-avr32](https://github.com/flogosec/qemu-avr32) at the commit in [`qemu.rev`](qemu.rev) (`4e002ca1b61fadd4e99c68e669ae507db229e2c3`, QEMU 8.0.50). Apply them in numeric order with `patch -p1` from the root of that checkout. They stay on that fork. They are not a rebase onto upstream QEMU.

The series is the simulator behind the UC3A0512 execute tests: ucr2, soft-float, the part the toolchain images already target. An assembly suite comes first. `gcc.c-torture/execute` runs only after that suite is green. Java, SIMD, cache, TLB, the sixteen single-precision coprocessor operations, and a full interrupt controller stay unimplemented.

## Patches

`10-uc3-nofpu-opcodes.patch` fills integer operations a no-FPU compiler can emit. `stcond` stores only when L is set, copies L into Z, and leaves L set. `rete` is what clears L. `memc`, `mems`, and `memt` operate on a bit in a big-endian word. `macwh.d` is the word-by-halfword multiply-accumulate into an even register pair. `sleep` returns, because this machine has no interrupt controller. Bit 7 of its operand clears `SR[GM]`.

`11-uc3-dsp-fixed-point.patch` adds the saturating and fractional DSP operations used by a later embedded-C fixed-point port: `subhh.w`, `mulnhh.w`, `mulsathh.h`, `mulsathh.w`, `mulsatrndhh.h`, `mulsatrndwh.w`, `mulsatwh.w`, `mulnwh.d`, `mulwh.d`, `muls.d`, `satadd.h`, `satadd.w`, `satsub.h`, `satsub.w` (register and immediate), `sats`, `satrnds`, and `satrndu`. Q is sticky. A result that fits does not clear a Q that an earlier instruction set.

`12-uc3-sim.patch` adds `-M uc3-sim`. Flash is 512 KiB of ROM at `0x80000000`. SRAM is 64 KiB at `0x00000000`. Anything else exits with status 99. `load_elf` places each segment at its physical address, and the ELF entry becomes the PC after reset. `-bios` is the image. `-kernel` is used when `-bios` is absent. An illegal instruction on this machine also exits 99.

`13-uc3-semihost.patch` connects `breakpoint` (`0xd673`) to QEMU's `-semihosting` flag. `r12` is the operation and `r11` is the argument. Operation 1 writes the low byte of `r11` and continues at the next instruction. Operation 2 exits with the low 8 bits of `r11` as the process status. Any other operation exits 99. With the flag off, `breakpoint` raises the debug exception.

## Build

The suite runs on Linux. Debian 12 supplies the libraries below. Ubuntu 24.04 does too. From the patched QEMU tree:

```sh
git submodule update --init ui/keycodemapdb
mkdir build
cd build
../configure --target-list=avr32-softmmu --disable-docs --disable-werror
ninja
```

`configure` needs `gcc`, `g++`, `make`, `ninja`, `meson`, `python3`, `pkg-config`, `libglib2.0-dev`, `libpixman-1-dev`, and `zlib1g-dev`. The binary is `build/qemu-system-avr32`.

This fork's `target/avr32/cpu.h` uses the old `uint` typedef. Current glibc and current MinGW do not provide it. Add this after the includes in that header, and leave it out of these patches:

```c
typedef unsigned int uint;
```

An empty machine is the build check. It should exit 99 and report an illegal instruction at `0x80000000`:

```sh
./qemu-system-avr32 -M uc3-sim -display none -nographic -monitor none -serial none
```

Plain `-semihosting` writes a guest byte to stderr. This puts it on stdout:

```sh
./qemu-system-avr32 -M uc3-sim -display none -nographic -monitor none -serial none \
  -chardev stdio,id=semi,mux=off,signal=off \
  -semihosting-config enable=on,chardev=semi,target=native \
  -bios prog.elf
```

`avr32-as` and `avr32-gcc` come from the published toolchain image, `ghcr.io/lmorrisonnautel/avr32-gnu-toolchain`. The official recreation (`3.4.3.820`) assembles the first suite. A Windows build of this QEMU can compile the same patches. It does not host the compiler or DejaGnu.
