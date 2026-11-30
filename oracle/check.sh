#!/bin/bash
# Compile the codegen corpus and check properties of the AVR32 objects.
# ORACLE_RECORD=1 writes oracle/baseline. Otherwise a missing baseline records
# once, and an existing baseline is compared.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
src=${root}/src
out=${root}/out
base=${root}/baseline
mkdir -p "${out}"

record=0
if [[ "${ORACLE_RECORD:-}" == 1 || ! -f ${base}/MANIFEST ]]; then
    record=1
    mkdir -p "${base}"
fi

fail() {
    echo "oracle: $*" >&2
    exit 1
}

cc_one() {
    local march=$1 opt=$2 file=$3 tag=$4
    shift 4
    local stem name obj dis
    stem=$(basename "${file}")
    stem=${stem%.*}
    name=${march}-${opt}-${stem}${tag}
    obj=${out}/${name}.o
    dis=${out}/${name}.dis
    if [[ ${file} == *.cpp ]]; then
        avr32-g++ -march="${march}" -"${opt}" -c "$@" "${file}" -o "${obj}"
    else
        avr32-gcc -march="${march}" -"${opt}" -c "$@" "${file}" -o "${obj}"
    fi
    avr32-objdump -d "${obj}" > "${dis}"
    summarize "${dis}" > "${out}/${name}.sum"
    printf '%s\n' "${name}"
}

summarize() {
    awk '
        /^[0-9a-fA-F]+ <.*>:$/ {
            fn = $2
            gsub(/[<>:]/, "", fn)
            next
        }
        /^[[:space:]]+[0-9a-fA-F]+:/ {
            line = $0
            sub(/^.*\t/, "", line)
            split(line, a, /[ \t,]+/)
            if (fn != "" && a[1] != "")
                print fn, a[1]
        }
    ' "$1" | sort -u
}

opcodes() {
    local dis=$1 func=$2
    awk -v fn="${func}" '
        $0 ~ ("<" fn ">:") { on = 1; next }
        /^[0-9a-fA-F]+ <.*>:$/ { if (on) exit }
        on && /^[[:space:]]+[0-9a-fA-F]+:/ {
            line = $0
            sub(/^.*\t/, "", line)
            split(line, a, /[ \t,]+/)
            print a[1]
        }
    ' "${dis}"
}

has_op() {
    local dis=$1 func=$2 op=$3
    opcodes "${dis}" "${func}" | grep -F -x -q -- "${op}"
}

forbid_op() {
    local dis=$1 func=$2 op=$3
    if has_op "${dis}" "${func}" "${op}"; then
        fail "${dis} ${func} contains ${op}"
    fi
}

require_op() {
    local dis=$1 func=$2 op=$3
    if ! has_op "${dis}" "${func}" "${op}"; then
        fail "${dis} ${func} lacks ${op}"
    fi
}

arches=(ucr1 ucr2 ucr2nomul ucr3 ucr3fp)
opts=(O0 O2 Os)
units=(
    calls.c interrupt.c softfloat.c mul.c div64.c
    delay.c sleep.c rmw.c align.c setjmp.c reorg.c constaddr.c
)

names=()
for march in "${arches[@]}"; do
    for opt in "${opts[@]}"; do
        for unit in "${units[@]}"; do
            names+=("$(cc_one "${march}" "${opt}" "${src}/${unit}" "")")
        done
        names+=("$(cc_one "${march}" "${opt}" "${src}/throw.cpp" "" -fexceptions)")
    done
done

# Hard float is not a shipped multilib. Record it separately from the
# soft-float objects, which must not contain coprocessor opcodes.
names+=("$(cc_one ucr3fp O2 "${src}/softfloat.c" -hard -mhard-float)")

for march in "${arches[@]}"; do
    for opt in "${opts[@]}"; do
        dis=${out}/${march}-${opt}-interrupt.dis
        require_op "${dis}" isr_full rete
        require_op "${dis}" isr_half rete
        require_op "${dis}" isr_none rete
        forbid_op "${dis}" ordinary rete

        dis=${out}/${march}-${opt}-softfloat.dis
        for op in fadd.s fsub.s fmul.s fmac.s fneg.s fabs.s ldc stc; do
            forbid_op "${dis}" addf "${op}"
            forbid_op "${dis}" addd "${op}"
        done
        if ! avr32-nm "${out}/${march}-${opt}-softfloat.o" | grep -Eq '__avr32_f|__addsf3|__adddf3'; then
            fail "${march} ${opt} soft-float did not call a floating-point helper"
        fi

        dis=${out}/${march}-${opt}-align.dis
        for func in read_odd copy_odd; do
            for op in ld.w st.w ld.d st.d; do
                forbid_op "${dis}" "${func}" "${op}"
            done
        done

        dis=${out}/${march}-${opt}-delay.dis
        require_op "${dis}" delay_some sub
        require_op "${dis}" delay_some brne

        dis=${out}/${march}-${opt}-sleep.dis
        require_op "${dis}" snooze sleep

        dis=${out}/${march}-${opt}-rmw.dis
        require_op "${dis}" set_bit mems

        dis=${out}/${march}-${opt}-calls.dis
        if grep -q 'GOT\|got(' "${dis}"; then
            fail "${dis} references a GOT"
        fi

        sym=${out}/${march}-${opt}-throw.o
        if ! avr32-nm "${sym}" | grep -q '__gxx_personality_sj0'; then
            fail "${sym} is not using the setjmp/longjmp personality"
        fi
        if avr32-nm "${sym}" | grep -q '__gxx_personality_v0'; then
            fail "${sym} uses DWARF personality __gxx_personality_v0"
        fi
    done
done

for opt in "${opts[@]}"; do
    dis=${out}/ucr2nomul-${opt}-mul.dis
    for op in mul muls mulu muls.d mulu.d mac; do
        forbid_op "${dis}" mul_ints "${op}"
    done
done

linklog=${out}/mpart-uc3a0512.log
avr32-gcc -mpart=uc3a0512 -O2 -v "${src}/main.c" -o "${out}/mpart-uc3a0512.elf" >"${linklog}" 2>&1 || {
    cat "${linklog}" >&2
    fail "uc3a0512 link failed"
}
if ! grep -q 'avr32elf_uc3a0512' "${linklog}"; then
    fail "uc3a0512 link did not select emulation avr32elf_uc3a0512"
fi

crt=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=crt0.o)
[[ -f ${crt} ]] || fail "crt0.o not found (${crt})"
avr32-objdump -r "${crt}" > "${out}/crt0.rel"
for sym in main _data _edata _end; do
    if ! grep -q "${sym}" "${out}/crt0.rel"; then
        fail "crt0 is missing a relocation for ${sym}"
    fi
done

libc=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=libc.a)
[[ -f ${libc} ]] || fail "libc.a not found (${libc})"
avr32-objdump -d "${libc}" > "${out}/libc.dis"
awk '
    /^[0-9a-fA-F]+ <memcpy>:$/ { on = 1; next }
    /^[0-9a-fA-F]+ <.*>:$/ { if (on) exit }
    on { print }
' "${out}/libc.dis" > "${out}/memcpy.dis"
[[ -s ${out}/memcpy.dis ]] || fail "libc has no memcpy disassembly"
grep -q $'\tld\.ub' "${out}/memcpy.dis" || fail "UC3 memcpy has no ld.ub"
grep -q $'\tld\.w' "${out}/memcpy.dis" || fail "UC3 memcpy has no ld.w"

libgcc=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=libgcc.a)
[[ -f ${libgcc} ]] || fail "libgcc.a not found (${libgcc})"
avr32-nm "${libgcc}" > "${out}/libgcc.nm"
grep -q '__avr32_f64_add' "${out}/libgcc.nm" || fail "libgcc is missing __avr32_f64_add"
grep -q '__avr32_f32_add' "${out}/libgcc.nm" || fail "libgcc is missing __avr32_f32_add"

setjmp_obj=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=setjmp.o)
if [[ -f ${setjmp_obj} ]]; then
    avr32-objdump -d "${setjmp_obj}" > "${out}/setjmp-libc.dis"
else
    awk '
        /^[0-9a-fA-F]+ <setjmp>:$/ { on = 1; next }
        /^[0-9a-fA-F]+ <.*>:$/ { if (on) exit }
        on { print }
    ' "${out}/libc.dis" > "${out}/setjmp-libc.dis"
fi
[[ -s ${out}/setjmp-libc.dis ]] || fail "no libc setjmp disassembly"
grep -q $'\tstm' "${out}/setjmp-libc.dis" || fail "libc setjmp does not stm the register set"

if [[ ${record} -eq 1 ]]; then
    rm -rf "${base}"
    mkdir -p "${base}"
    : > "${base}/MANIFEST"
    for name in "${names[@]}"; do
        cp "${out}/${name}.sum" "${base}/${name}.sum"
        printf '%s\n' "${name}.sum" >> "${base}/MANIFEST"
    done
    echo "oracle: recorded ${#names[@]} summaries in ${base}"
    exit 0
fi

for name in "${names[@]}"; do
    [[ -f ${base}/${name}.sum ]] || fail "missing baseline ${name}.sum"
    if ! diff -u "${base}/${name}.sum" "${out}/${name}.sum"; then
        fail "mnemonic summary changed for ${name}"
    fi
done
echo "oracle: ${#names[@]} summaries match the 4.4.7 baseline"
