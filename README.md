# AVR32 GNU toolchain

Docker image that rebuilds the final Atmel/Microchip bare-metal AVR32 toolchain for UC3 parts. The image is aimed at CI jobs: `avr32-gcc` is on `PATH`, and the compiler is checked by compiling a small UC3 program before the image is published.

This work is undertaken on a best-effort basis. There is no warranty of suitability for any purpose.

The published toolchain is **3.4.3.820** (August 2015). Its compiler versions are unchanged from the 3.4.2 source drop:

| Piece | Version |
| --- | --- |
| GCC | 4.4.7, languages C and C++98 |
| Binutils | 2.23.1 |
| Newlib | 1.16.0 |
| Device headers | 6.2.0.742 |
| Target | `avr32` ELF, installed as `avr32-gcc` |

GCC 4.4.7 implements C++98. C++11 and C++14 are not available from this compiler.

## What is included

The build follows Atmel's bare-metal package list: binutils, a C bootstrap compiler, newlib, then the final C/C++ compiler. That is the toolchain used for UC3 firmware.

The separate AVR32 Linux toolchain (uClibc, a second `avr32-linux` compiler, kernel headers) is not built. GDB is not built either; Atmel had already removed it from the Linux-hosted 3.4.2 packages. The official device-header zip is installed whole, so a few AP7000 headers are present next to the UC3 headers. No AP7 or Linux C library is built.

## Image layout

The image is built in three stages.

1. **Fetch.** A current Debian image downloads the pinned tarballs in [`sources.list`](sources.list) and checks SHA-256.
2. **Compile.** Debian 8 (Jessie) builds the tools. That host is old enough for GCC 4.4.7, Binutils 2.23.1, Autoconf 2.64, and Automake 1.11.1. Binutils is linked with `-all-static` when the link succeeds, and the final GCC is linked with `-static`. If a full static link fails, the build retries with `-static-libgcc -static-libstdc++`. GMP, MPFR, and MPC are built as static libraries and linked into the compiler.
3. **Runtime.** The installed tree under `/opt/avr32` is copied onto `debian:bookworm-slim`, with GNU make, `libstdc++6`, and `zlib1g`. Binaries built against Jessie's glibc run on Bookworm. The extra libraries cover a compiler that did not end up fully static.

`avr32-gcc --version` reports `AVR_32_bit_GNU_Toolchain_3.4.3_820`.

## Use in CI

Pick the image tag for the toolchain that job should use. `3.4.3.820` is the final Atmel release and does not move.

```yaml
jobs:
  firmware:
    runs-on: ubuntu-latest
    container: ghcr.io/lmorrisonnautel/avr32-gnu-toolchain:3.4.3.820
    steps:
      - uses: actions/checkout@v4
      - run: avr32-gcc -mpart=uc3a0512 -O2 -o firmware.elf main.c
```

Locally:

```bash
docker build -t avr32-gnu-toolchain:3.4.3.820 .
docker run --rm avr32-gnu-toolchain:3.4.3.820
```

Published tags are the names in [`image-tags`](image-tags) for the commit that was built:

| Tag | Meaning |
| --- | --- |
| `3.4.3.820` | Immutable recreation of the final Atmel release. Never reuse this name for another compiler. |
| `3.4.3` | Same official recreation. |
| `official` | Alias of that recreation, including after a newer port exists. |
| `latest` | Default CI image. This is the one alias that may move to a newer port. |

`4.4.7-fixes` is the same compiler plus two repairs, published by its own workflow rather than [`image-tags`](image-tags). An integer `__builtin_mems` address emits `mems`. `__sync_val_compare_and_swap` clears the lock bit with `csrf 5` when the compare misses. `3.4.3.820` and `official` stay on the unrepaired compiler.

`binutils-2.25.1` keeps that same GCC 4.4.7 and Newlib 1.16.0 and builds them with Binutils 2.25.1, so a later compiler has an assembler and linker to land on. Its codegen oracle compares the official mnemonic baseline. `3.4.3.820` and `official` stay on Binutils 2.23.1.

`gcc-4.9` is GCC 4.9.4 and Binutils 2.25.1, still with Newlib 1.16.0. It accepts C++11. Aligned 1, 2, and 4 byte atomics are lock-free: a word uses `ssrf` / `ld.w` / `stcond`, and a byte or halfword shifts that word. Its oracle checks the UC3 contract (alignment, soft-float, interrupts, `crt0`, `setjmp`, `memcpy`), links a C++11 program built with `-fno-exceptions -fno-rtti`, links one setjmp/longjmp `throw` / `catch`, and checks those atomics. Its mnemonic snapshot is `oracle/baseline-gcc49`. C++14 and a newer C library are later.

`binutils-2.30` keeps that GCC 4.9.4 backend and Newlib 1.16.0 and builds them with Binutils 2.30, the release that was current when GCC 6.5 shipped. Its codegen oracle compares `oracle/baseline-gcc49`. `gcc-4.9` stays on Binutils 2.25.1.

`gcc-6.5` is GCC 6.5.0 and Binutils 2.30, still with Newlib 1.16.0. C++14 is the default dialect. It has the same lock-free 1, 2, and 4 byte atomics as `gcc-4.9`. Its oracle runs the gcc-4.9 UC3 contract and compares `oracle/baseline-gcc49`, and it also links a `-std=c++14` program built with `-fno-exceptions -fno-rtti`. At `-O0`, GCC 6 adds a `nop` to hold a source location and may lay a `breq` / `rjmp` pair out as one `brne`. The oracle accepts those two differences and still rejects every other mnemonic change. Register allocation stays reload, and exceptions stay setjmp/longjmp.

Git tag `v3.4.3.820` is the source snapshot for that image. Pushing `main`, pushing a `v*` tag, or running the workflow by hand publishes whatever [`image-tags`](image-tags) lists on that commit. A later port lists its own tags and leaves `3.4.3.820` off the list, so it does not replace the official image. Re-run the workflow on git tag `v3.4.3.820` to publish the official image again.

The package is public: `ghcr.io/lmorrisonnautel/avr32-gnu-toolchain`. A newly created GHCR package starts private, so a later package needs its visibility set to public before other CI jobs can pull it.

## Sources

Scripts in this repository are MIT. The image downloads, and therefore redistributes in compiled form:

- GNU GCC, Binutils, GMP, MPFR, MPC, Autoconf, and Automake (GPL)
- Newlib
- Atmel's AVR32 3.4.2 patch series, from [embecosm/avr32-toolchain](https://github.com/embecosm/avr32-toolchain) commit `7ef4d7fae6b44c174ca5583a532076d0230eb5d4`
- Atmel device headers 6.2.0.742, from the archive in [monome/avr32-toolchain-linux](https://github.com/monome/avr32-toolchain-linux) commit `ac4fe6f831ffcd026147ce88bf8427df1678737b`

Microchip did not publish a separate 3.4.3 compiler patch tarball. The 3.4.3.820 manifest still lists GCC 4.4.7, Binutils 2.23.1, and Newlib 1.16.0; the header package moved to 6.2.0.742. MPC 0.9 is downloaded from the MPC project because the GNU FTP server no longer carries that tarball.

## Later compiler ports

`gcc-4.9` is that later compiler for C++11. `gcc-6.5` is the C++14 compiler. A C library newer than Newlib 1.16.0 is the next port. The Jessie builder and the Bookworm runtime stay useful for them: the runtime image does not have to stay on Debian 8 once the host tools can be built on a newer compiler.

Keep this recipe available when that work starts:

1. Leave git tag `v3.4.3.820` on the last commit that builds the Atmel 3.4.3.820 compiler.
2. On the forward-port commit, change [`image-tags`](image-tags) to new names, such as `gcc-14`, and do not list `3.4.3.820` or `official`.
3. Tag that port (`v<name>`) when it is worth selecting from CI. Jobs then choose `ghcr.io/lmorrisonnautel/avr32-gnu-toolchain:3.4.3.820` or the new tag.
