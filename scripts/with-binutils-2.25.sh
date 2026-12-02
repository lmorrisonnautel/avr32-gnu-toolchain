#!/bin/bash
# Build GCC 4.4.7 and Newlib 1.16.0 against Binutils 2.25.1.
# scripts/build-toolchain.sh stays the recipe for image tag 3.4.3.820.
set -euo pipefail

awk '
  /^PKGVERSION=/ {
    print "PKGVERSION=\"AVR_32_bit_GNU_Toolchain_3.4.3_820+binutils-2.25.1\""
    next
  }
  {
    orig = $0
    gsub(/binutils-2\.23\.1/, "binutils-2.25.1")
    gsub(/Binutils 2\.23\.1/, "Binutils 2.25.1")
    if (orig == "apply_patches \"${WORK}/binutils-2.23.1\" \"${PATCHES}/binutils\"") {
      print "set +e"
      print "apply_patches \"${WORK}/binutils-2.25.1\" \"${PATCHES}/binutils\""
      print "binutils_patch_status=$?"
      print "set -e"
      print "if [[ ${binutils_patch_status} -ne 0 ]]; then"
      print "    echo \"Atmel binutils patches did not apply cleanly; the 2.25 hook fills those registrations\""
      print "fi"
      print "if [[ ! -d /sources/extra-patches/binutils ]]; then"
      print "    echo \"missing Binutils 2.25 hook patches\" >&2"
      print "    exit 1"
      print "fi"
      print "apply_patches \"${WORK}/binutils-2.25.1\" /sources/extra-patches/binutils"
      print "find \"${WORK}/binutils-2.25.1\" \\( -name \"*.rej\" -o -name \"*.orig\" \\) -delete"
      print "grep -q bfd_elf32_avr32_vec \"${WORK}/binutils-2.25.1/bfd/configure.ac\""
      print "grep -q bfd_elf32_avr32_vec \"${WORK}/binutils-2.25.1/bfd/targets.c\""
      print "grep -q bfd_avr32_arch \"${WORK}/binutils-2.25.1/opcodes/configure.ac\""
      print "grep -q eavr32elf_uc3a0512.c \"${WORK}/binutils-2.25.1/ld/Makefile.am\""
      print "grep -q emulparams/avr32elf.sh \"${WORK}/binutils-2.25.1/ld/emulparams/avr32elf_uc3a0512.sh\""
    } else {
      print
    }
  }
' /sources/build-toolchain.sh > /tmp/build-toolchain-binutils.sh
chmod +x /tmp/build-toolchain-binutils.sh
exec /tmp/build-toolchain-binutils.sh
