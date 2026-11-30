#!/bin/bash
# Build the official toolchain, then the constant-address mems fix, without changing
# scripts/build-toolchain.sh. That script stays the recipe for image tag
# 3.4.3.820. This wrapper only runs inside the fixes image.
set -euo pipefail

awk '
  /^PKGVERSION=/ {
    print "PKGVERSION=\"AVR_32_bit_GNU_Toolchain_3.4.3_820+fixes\""
    next
  }
  { print }
  $0 == "apply_patches \"${WORK}/gcc-4.4.7\" \"${PATCHES}/gcc\"" {
    print "if [[ -d /sources/extra-patches/gcc ]]; then"
    print "    apply_patches \"${WORK}/gcc-4.4.7\" /sources/extra-patches/gcc"
    print "fi"
  }
' /sources/build-toolchain.sh > /tmp/build-toolchain-fixes.sh
chmod +x /tmp/build-toolchain-fixes.sh
exec /tmp/build-toolchain-fixes.sh
