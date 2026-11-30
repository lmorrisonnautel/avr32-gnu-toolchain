#!/bin/bash
# Build the bare-metal AVR32 UC3 toolchain (Atmel 3.4.3.820 component versions).
# The AVR32 Linux / uClibc target is intentionally not built.
set -euo pipefail

PREFIX=/opt/avr32
HOSTDEPS=/opt/host-deps
AUTOTOOLS=/opt/autotools
SRC=/sources
WORK=/tmp/work
NPROC="$(nproc)"
PKGVERSION="AVR_32_bit_GNU_Toolchain_3.4.3_820"
BUGURL="http://www.atmel.com/avr"
TARGET=avr32

export PATH="${AUTOTOOLS}/bin:${PREFIX}/bin:${PATH}"
export LANG=C
export LC_ALL=C

mkdir -p "${PREFIX}" "${HOSTDEPS}" "${AUTOTOOLS}" "${WORK}"
cd "${WORK}"

stage() {
    echo
    echo "======== $* ========"
}

extract() {
    local archive="$1"
    case "${archive}" in
        *.tar.bz2|*.tar.gz|*.tar.xz|*.tgz) tar -xf "${archive}" ;;
        *.zip) unzip -q "${archive}" ;;
        *) echo "unknown archive ${archive}" >&2; exit 1 ;;
    esac
}

apply_patches() {
    local dir="$1"
    local patchdir="$2"
    local patch level header
    shopt -s nullglob
    local patches=( "${patchdir}"/*.patch )
    shopt -u nullglob
    if [[ ${#patches[@]} -eq 0 ]]; then
        echo "no patches in ${patchdir}" >&2
        exit 1
    fi
    for patch in "${patches[@]}"; do
        header="$(grep -m1 '^+++ ' "${patch}" || true)"
        case "${header}" in
            "+++ b/"*) level=1 ;;
            *) level=0 ;;
        esac
        echo "  $(basename "${patch}") (-p${level})"
        patch -d "${dir}" -p"${level}" --forward --batch -i "${patch}"
    done
}

# Keep pregenerated bison/flex output. Jessie's bison 3 rejects these old grammars.
freeze_generated_sources() {
    find "$1" \( -name '*.c' -o -name '*.h' \) -exec touch {} +
}

build_autotool() {
    local archive="$1"
    local dir="$2"
    shift 2
    stage "Building ${dir}"
    extract "${archive}"
    pushd "${dir}"
    ./configure --prefix="${AUTOTOOLS}"
    if ! make -j"${NPROC}"; then
        mkdir -p doc
        touch doc/autoconf.info doc/standards.info doc/automake.info doc/automake-history.info
        make -j"${NPROC}"
    fi
    make install
    popd
    rm -rf "${dir}"
    hash -r
}

make_static() {
    # $1 is the preferred LDFLAGS value. A compile error fails the second
    # attempt as well; a static-link error falls back to libgcc/libstdc++ only.
    local ldflags="$1"
    shift
    if ! make -j"${NPROC}" MAKEINFO=true LDFLAGS="${ldflags}" "$@"; then
        echo "Link with LDFLAGS=${ldflags} failed; retrying with -static-libgcc -static-libstdc++."
        make -j"${NPROC}" MAKEINFO=true LDFLAGS="-static-libgcc -static-libstdc++" "$@"
    fi
}

stage "Autotools ${NPROC} jobs"
build_autotool "${SRC}/autoconf-2.64.tar.gz" autoconf-2.64
build_autotool "${SRC}/automake-1.11.1.tar.gz" automake-1.11.1
autoconf --version
automake --version

stage "GMP, MPFR, and MPC"
extract "${SRC}/gmp-5.0.2.tar.bz2"
pushd gmp-5.0.2
CFLAGS="-fPIC" ABI=64 ./configure \
    --prefix="${HOSTDEPS}" \
    --disable-shared \
    --enable-static
make -j"${NPROC}"
make install
popd

extract "${SRC}/mpfr-3.0.0.tar.bz2"
pushd mpfr-3.0.0
CFLAGS="-fPIC" ./configure \
    --prefix="${HOSTDEPS}" \
    --with-gmp="${HOSTDEPS}" \
    --disable-shared \
    --enable-static
make -j"${NPROC}"
make install
popd

extract "${SRC}/mpc-0.9.tar.gz"
pushd mpc-0.9
CFLAGS="-fPIC" ./configure \
    --prefix="${HOSTDEPS}" \
    --with-gmp="${HOSTDEPS}" \
    --with-mpfr="${HOSTDEPS}" \
    --disable-shared \
    --enable-static
make -j"${NPROC}"
make install
popd
rm -rf gmp-5.0.2 mpfr-3.0.0 mpc-0.9

stage "AVR32 patches"
extract "${SRC}/avr32-patches.tar.gz"
PATCHES="$(echo "${WORK}"/avr32-toolchain-*/patches)"
if [[ ! -d "${PATCHES}/gcc" || ! -d "${PATCHES}/binutils" || ! -d "${PATCHES}/newlib" ]]; then
    echo "AVR32 patch tree not found at ${PATCHES}" >&2
    exit 1
fi

stage "Binutils"
extract "${SRC}/binutils-2.23.1.tar.bz2"
apply_patches "${WORK}/binutils-2.23.1" "${PATCHES}/binutils"
BUILD="$(sh "${WORK}/binutils-2.23.1/config.guess")"
echo "build/host tuple: ${BUILD}"
pushd binutils-2.23.1
sed -i 's/AC_PREREQ(2.64)/AC_PREREQ(2.63)/g' configure.ac
sed -i 's/AC_PREREQ(2.64)/AC_PREREQ(2.63)/g' libiberty/configure.ac
sed -i 's/  \[m4_fatal(\[Please use exactly Autoconf \]/  \[m4_errprintn(\[Please use exactly Autoconf \]/g' config/override.m4
autoconf
for d in bfd opcodes binutils ld gas gprof; do
    ( cd "${d}" && autoreconf -f )
done
freeze_generated_sources "${WORK}/binutils-2.23.1"
popd

mkdir build-binutils
pushd build-binutils
CFLAGS="-Os -g0" "${WORK}/binutils-2.23.1/configure" \
    --target="${TARGET}" \
    --build="${BUILD}" \
    --host="${BUILD}" \
    --prefix="${PREFIX}" \
    --disable-nls \
    --disable-werror \
    --with-pkgversion="${PKGVERSION}" \
    --with-bugurl="${BUGURL}"
make all-bfd TARGET-bfd=headers MAKEINFO=true
rm -f bfd/Makefile
make configure-host MAKEINFO=true
make_static -all-static
make install MAKEINFO=true
popd
rm -rf build-binutils binutils-2.23.1
hash -r

stage "GCC sources"
extract "${SRC}/gcc-4.4.7.tar.bz2"
apply_patches "${WORK}/gcc-4.4.7" "${PATCHES}/gcc"
pushd gcc-4.4.7
sed -i 's/m4_copy(\[AC_PREREQ\]/m4_copy_force(\[AC_PREREQ\]/g' config/override.m4
sed -i 's/m4_copy(\[_AC_PREREQ\]/m4_copy_force(\[_AC_PREREQ\]/g' config/override.m4
sed -i 's/  \[m4_fatal(\[Please use exactly Autoconf \]/  \[m4_errprintn(\[Please use exactly Autoconf \]/g' config/override.m4
autoconf
popd

gmp_flags=(
    --with-gmp="${HOSTDEPS}"
    --with-mpfr="${HOSTDEPS}"
    --with-mpc="${HOSTDEPS}"
    --with-mpfr-include="${HOSTDEPS}/include"
    --with-mpfr-lib="${HOSTDEPS}/lib"
)

stage "Bootstrap GCC (C, no headers)"
mkdir build-gcc-bootstrap
pushd build-gcc-bootstrap
CFLAGS="-Os -g0" "${WORK}/gcc-4.4.7/configure" \
    --target="${TARGET}" \
    --build="${BUILD}" \
    --host="${BUILD}" \
    --prefix="${PREFIX}" \
    --disable-libssp \
    --disable-shared \
    --disable-threads \
    --disable-nls \
    --disable-libstdcxx-pch \
    --without-headers \
    --enable-languages=c \
    --with-pkgversion="${PKGVERSION}" \
    --with-bugurl="${BUGURL}" \
    "${gmp_flags[@]}"
make -j"${NPROC}" MAKEINFO=true
make install MAKEINFO=true
popd
rm -rf build-gcc-bootstrap
hash -r
command -v avr32-gcc

stage "Newlib"
extract "${SRC}/newlib-1.16.0.tar.gz"
apply_patches "${WORK}/newlib-1.16.0" "${PATCHES}/newlib"
pushd newlib-1.16.0
for i in newlib/libc/machine/avr32 newlib/libc/machine newlib/libc/sys/avr32 newlib/libc/sys; do
    if [[ ! -d "${i}" ]]; then
        continue
    fi
    pushd "${i}"
    aclocal -I ../.. -I ../../.. -I ../../../..
    autoconf
    automake --cygnus Makefile
    popd
done
popd

mkdir build-newlib
pushd build-newlib
"${WORK}/newlib-1.16.0/configure" \
    --target="${TARGET}" \
    --build="${BUILD}" \
    --host="${BUILD}" \
    --prefix="${PREFIX}" \
    --enable-newlib-io-long-long \
    --enable-newlib-io-long-double \
    --enable-newlib-io-pos-args \
    --enable-newlib-reent-small \
    --enable-target-optspace
make -j"${NPROC}" MAKEINFO=true
make install MAKEINFO=true
popd
rm -rf build-newlib newlib-1.16.0

stage "Final GCC (C and C++)"
mkdir build-gcc
pushd build-gcc
CFLAGS="-Os -g0" "${WORK}/gcc-4.4.7/configure" \
    --target="${TARGET}" \
    --build="${BUILD}" \
    --host="${BUILD}" \
    --prefix="${PREFIX}" \
    --enable-languages=c,c++ \
    --disable-nls \
    --disable-libssp \
    --disable-libstdcxx-pch \
    --with-dwarf2 \
    --enable-version-specific-runtime-libs \
    --disable-shared \
    --with-newlib \
    --enable-__cxa_atexit \
    --with-pkgversion="${PKGVERSION}" \
    --with-bugurl="${BUGURL}" \
    "${gmp_flags[@]}"
make_static -static
make install MAKEINFO=true
popd
rm -rf build-gcc gcc-4.4.7

stage "Device headers"
rm -rf headers
mkdir headers
unzip -q "${SRC}/avr32-headers-6.2.0.742.zip" -d headers
header_src="$(find headers -type d -name avr32 -print -quit)"
if [[ -z "${header_src}" ]]; then
    echo "device header package has no avr32 directory" >&2
    exit 1
fi
mkdir -p "${PREFIX}/${TARGET}/include/avr32"
cp -a "${header_src}/." "${PREFIX}/${TARGET}/include/avr32/"

stage "Prune and strip host executables"
rm -rf "${PREFIX}/share"
find "${PREFIX}" -name '*.la' -delete
while IFS= read -r -d '' bin; do
    if file -b "${bin}" | grep -q 'ELF .* executable'; then
        strip --strip-unneeded "${bin}" || true
    fi
done < <(find "${PREFIX}/bin" "${PREFIX}/libexec" -type f -print0)

cat > "${PREFIX}/NOTICE" <<EOF
Bare-metal AVR32 UC3 toolchain.
Package version: ${PKGVERSION}
Target: ${TARGET}
Components: GCC 4.4.7, Binutils 2.23.1, Newlib 1.16.0, device headers 6.2.0.742.
The AVR32 Linux / uClibc toolchain is not included.
Host support libraries GMP 5.0.2, MPFR 3.0.0, and MPC 0.9 are linked into the tools.
EOF

stage "Host dynamic dependencies"
find "${PREFIX}/bin" "${PREFIX}/libexec" -type f -print0 | while IFS= read -r -d '' bin; do
    if file -b "${bin}" | grep -q 'ELF .* executable'; then
        echo "== ${bin}"
        ldd "${bin}" || true
    fi
done

rm -rf "${WORK}"
stage "Toolchain installed to ${PREFIX}"
df -h /
