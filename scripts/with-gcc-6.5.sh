#!/bin/bash
# Build GCC 6.5.0 and Newlib 1.16.0 against Binutils 2.30.
# scripts/build-toolchain.sh stays the recipe for image tag 3.4.3.820.
# The Atmel binutils series is not applied. The AVR32 port is the 2.30 patch.
# The Atmel GCC series is not applied. The UC3 backend is the gcc-6.5 patch.
set -euo pipefail

awk '
  /^PKGVERSION=/ {
    print "PKGVERSION=\"AVR_32_bit_GNU_Toolchain_3.4.3_820+gcc-6.5.0+binutils-2.30\""
    next
  }
  {
    orig = $0
    if (skip_gcc_autoconf) {
      if (orig == "popd")
        skip_gcc_autoconf = 0
      next
    }
    if (orig == "apply_patches \"${WORK}/binutils-2.23.1\" \"${PATCHES}/binutils\"") {
      print "if [[ ! -d /sources/extra-patches/binutils ]]; then"
      print "    echo \"missing Binutils 2.30 AVR32 patch\" >&2"
      print "    exit 1"
      print "fi"
      print "apply_patches \"${WORK}/binutils-2.30\" /sources/extra-patches/binutils"
      print "grep -q bfd_elf32_avr32_vec \"${WORK}/binutils-2.30/bfd/configure.ac\""
      print "grep -q bfd_elf32_avr32_vec \"${WORK}/binutils-2.30/bfd/targets.c\""
      print "grep -q bfd_avr32_arch \"${WORK}/binutils-2.30/opcodes/configure.ac\""
      print "grep -q eavr32elf_uc3a0512.c \"${WORK}/binutils-2.30/ld/Makefile.am\""
      print "grep -q 'emulparams/avr32elf.sh' \"${WORK}/binutils-2.30/ld/emulparams/avr32elf_uc3a0512.sh\""
      next
    }
    if (orig == "apply_patches \"${WORK}/gcc-4.4.7\" \"${PATCHES}/gcc\"") {
      print "if [[ ! -d /sources/extra-patches/gcc ]]; then"
      print "    echo \"missing GCC 6.5 AVR32 patch\" >&2"
      print "    exit 1"
      print "fi"
      print "apply_patches \"${WORK}/gcc-6.5.0\" /sources/extra-patches/gcc"
      next
    }
    if (orig == "pushd gcc-4.4.7") {
      skip_gcc_autoconf = 1
      next
    }
    if (orig == "    \"${gmp_flags[@]}\"") {
      print orig " \\"
      print "    --enable-sjlj-exceptions"
      next
    }
    if (orig == "stage \"Bootstrap GCC (C, no headers)\"")
      in_bootstrap = 1
    if (in_bootstrap && orig == "make -j\"${NPROC}\" MAKEINFO=true") {
      print "set +e"
      print "make -j\"${NPROC}\" MAKEINFO=true"
      print "bootstrap_status=$?"
      print "set -e"
      print "if [[ ${bootstrap_status} -ne 0 ]]; then"
      print "  echo \"==== avr32/libgcc exception probe ====\""
      print "  sed -n \"/setjmp.longjmp exceptions/,/result:/p\" avr32/libgcc/config.log | head -n 80 || true"
      print "  echo \"==== avr32/libgcc compiler crashes ====\""
      print "  grep -n -E -C 4 \"internal compiler error|Segmentation fault\" avr32/libgcc/config.log | head -n 80 || true"
      print "  exit ${bootstrap_status}"
      print "fi"
      in_bootstrap = 0
      next
    }
    gsub(/binutils-2\.23\.1/, "binutils-2.30")
    gsub(/Binutils 2\.23\.1/, "Binutils 2.30")
    gsub(/gcc-4\.4\.7/, "gcc-6.5.0")
    gsub(/GCC 4\.4\.7/, "GCC 6.5.0")
    gsub(/gcc-6\.5\.0\.tar\.bz2/, "gcc-6.5.0.tar.xz")
    print
  }
' /sources/build-toolchain.sh > /tmp/build-toolchain-gcc65.sh
chmod +x /tmp/build-toolchain-gcc65.sh
exec /tmp/build-toolchain-gcc65.sh
