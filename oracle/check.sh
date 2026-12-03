#!/bin/bash
# Compile the codegen corpus and check properties of the AVR32 objects.
# ORACLE_PROFILE=official checks the published 3.4.3.820 image.
# ORACLE_PROFILE=fixes checks the 4.4.7-fixes image, including the constant
# mems repair and the compare-and-swap lock-bit repair, and uses
# oracle/baseline-fixes.
# ORACLE_PROFILE=gcc49 checks the GCC 4.9.4 image: the same UC3 contract,
# the absolute mems repair, a C++11 language link, one SJLJ throw,
# that a direct call and an address load use the call and lda.w pseudos,
# and that 1, 2, and 4 byte C++11 atomics are inline and lock-free.
# Its mnemonic baseline is oracle/baseline-gcc49, recorded only when
# ORACLE_RECORD=1. A missing baseline does not compare summaries with GCC 4.4.7.
# ORACLE_PROFILE=gcc6 checks the GCC 6.5.0 image the same way, compares that
# same baseline, and also links one -std=c++14 program. At -O0, GCC 6 inserts
# a nop so a source location still has an instruction, and it may lay a
# breq/rjmp pair out as one brne. Those two differences are accepted.
# Any other mnemonic change still fails.
# ORACLE_RECORD=1 writes that profile's baseline. A missing baseline records
# once for official and fixes; an existing baseline is compared.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
src=${root}/src
out=${root}/out
profile=${ORACLE_PROFILE:-official}
case "${profile}" in
    official) base=${root}/baseline ;;
    fixes) base=${root}/baseline-fixes ;;
    gcc49|gcc6) base=${root}/baseline-gcc49 ;;
    *) echo "oracle: unknown ORACLE_PROFILE ${profile}" >&2; exit 1 ;;
esac
mkdir -p "${out}"

record=0
problems=0
if [[ "${ORACLE_RECORD:-}" == 1 ]]; then
    record=1
    mkdir -p "${base}"
elif [[ ! -f ${base}/MANIFEST && ${profile} != gcc49 && ${profile} != gcc6 ]]; then
    record=1
    mkdir -p "${base}"
fi

fail() {
    echo "oracle: $*" >&2
    exit 1
}

note() {
    echo "oracle: $*" >&2
    problems=$((problems + 1))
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
    extra=()
    if [[ ${tag} != -hard ]]; then
        extra+=(-msoft-float)
    fi
    if [[ ${file} == *.cpp ]]; then
        avr32-g++ -march="${march}" -"${opt}" "${extra[@]}" -c "$@" "${file}" -o "${obj}" || return 1
    else
        avr32-gcc -march="${march}" -"${opt}" "${extra[@]}" -c "$@" "${file}" -o "${obj}" || return 1
    fi
    avr32-objdump -d "${obj}" > "${dis}" || return 1
    summarize "${dis}" > "${out}/${name}.sum"
    printf '%s\n' "${name}"
}

record_one() {
    local name
    if ! name=$(cc_one "$@"); then
        fail "compile failed: $*"
    fi
    names+=("${name}")
}

# Local labels (1:, .Lfoo:) stay inside the current function.
summarize() {
    awk '
        function fname(line,    name) {
            if (line !~ /^[0-9a-fA-F]+ <[^>]+>:$/)
                return ""
            name = line
            sub(/^[^<]*</, "", name)
            sub(/>:$/, "", name)
            if (name ~ /^[.]/ || name ~ /^[0-9]+$/)
                return ""
            return name
        }
        function opcode(line,    n, fields, a) {
            if (line !~ /^[[:space:]]+[0-9a-fA-F]+:/)
                return ""
            n = split(line, fields, "\t")
            if (n < 3)
                return ""
            split(fields[3], a, /[ ,]+/)
            return a[1]
        }
        {
            got = fname($0)
            if (got != "") {
                fn = got
                next
            }
            op = opcode($0)
            if (fn != "" && op != "")
                print fn, op
        }
    ' "$1" | sort -u
}

opcodes() {
    local dis=$1 func=$2
    awk -v fn="${func}" '
        function fname(line,    name) {
            if (line !~ /^[0-9a-fA-F]+ <[^>]+>:$/)
                return ""
            name = line
            sub(/^[^<]*</, "", name)
            sub(/>:$/, "", name)
            if (name ~ /^[.]/ || name ~ /^[0-9]+$/)
                return ""
            return name
        }
        function opcode(line,    n, fields, a) {
            if (line !~ /^[[:space:]]+[0-9a-fA-F]+:/)
                return ""
            n = split(line, fields, "\t")
            if (n < 3)
                return ""
            split(fields[3], a, /[ ,]+/)
            return a[1]
        }
        {
            got = fname($0)
            if (got == fn) { on = 1; next }
            if (got != "" && on) exit
            if (on) {
                op = opcode($0)
                if (op != "")
                    print op
            }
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
        note "${dis} ${func} contains ${op}"
    fi
}

require_op() {
    local dis=$1 func=$2 op=$3
    if ! has_op "${dis}" "${func}" "${op}"; then
        note "${dis} ${func} lacks ${op}"
    fi
}

arches=(ucr1 ucr2 ucr2nomul ucr3 ucr3fp)
opts=(O0 O2 Os)
units=(
    calls.c interrupt.c softfloat.c mul.c div64.c
    delay.c sleep.c rmw.c align.c reorg.c constaddr.c
)

names=()
for march in "${arches[@]}"; do
    for opt in "${opts[@]}"; do
        for unit in "${units[@]}"; do
            record_one "${march}" "${opt}" "${src}/${unit}" ""
        done
        record_one "${march}" "${opt}" "${src}/throw.cpp" "" -fexceptions
        if [[ ${profile} == fixes || ${profile} == gcc49 || ${profile} == gcc6 ]]; then
            record_one "${march}" "${opt}" "${src}/rmw_abs.c" ""
        fi
    done
    # GCC 4.4.7 ICEs on this builtin once the jump is optimized.
    record_one "${march}" O0 "${src}/setjmp.c" ""
done

# Hard float is not a shipped multilib. Record it separately from the
# soft-float objects, which must not contain coprocessor opcodes.
record_one ucr3fp O2 "${src}/softfloat.c" -hard -mhard-float

for march in "${arches[@]}"; do
    for opt in "${opts[@]}"; do
        dis=${out}/${march}-${opt}-interrupt.dis
        require_op "${dis}" isr_full rete
        require_op "${dis}" isr_half rete
        require_op "${dis}" isr_none rete
        forbid_op "${dis}" ordinary rete

        dis=${out}/${march}-${opt}-softfloat.dis
        for op in cop fadd.s fsub.s fmul.s fmac.s fneg.s fabs.s ldc stc; do
            forbid_op "${dis}" addf "${op}"
            forbid_op "${dis}" addd "${op}"
        done
        if ! avr32-nm "${out}/${march}-${opt}-softfloat.o" | grep -Eq '__avr32_f|__addsf3|__adddf3'; then
            note "${march} ${opt} soft-float did not call a floating-point helper"
        fi

        dis=${out}/${march}-${opt}-align.dis
        require_op "${dis}" read_odd ld.ub
        # -O0 spills the pointer with an aligned ld.w/st.w. The packed
        # field itself is the ld.ub above. Optimized code has no spill.
        if [[ ${opt} != O0 ]]; then
            for func in read_odd copy_odd; do
                for op in ld.w st.w ld.d st.d; do
                    forbid_op "${dis}" "${func}" "${op}"
                done
            done
        fi

        dis=${out}/${march}-${opt}-delay.dis
        require_op "${dis}" delay_some sub
        require_op "${dis}" delay_some brne

        dis=${out}/${march}-${opt}-sleep.dis
        require_op "${dis}" snooze sleep

        dis=${out}/${march}-${opt}-rmw.dis
        require_op "${dis}" set_bit mems

        dis=${out}/${march}-${opt}-calls.dis
        if grep -q 'GOT\|got(' "${dis}"; then
            note "${dis} references a GOT"
        fi

        sym=${out}/${march}-${opt}-throw.o
        if ! avr32-nm "${sym}" | grep -q '__gxx_personality_sj0'; then
            note "${sym} is not using the setjmp/longjmp personality"
        fi
        if avr32-nm "${sym}" | grep -q '__gxx_personality_v0'; then
            note "${sym} uses DWARF personality __gxx_personality_v0"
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
if ! avr32-gcc -mpart=uc3a0512 -O2 -v "${src}/main.c" -o "${out}/mpart-uc3a0512.elf" >"${linklog}" 2>&1; then
    cat "${linklog}" >&2
    note "uc3a0512 link failed"
elif ! grep -q 'avr32elf_uc3a0512' "${linklog}"; then
    note "uc3a0512 link did not select emulation avr32elf_uc3a0512"
fi

crt=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=crt0.o)
if [[ ! -f ${crt} ]]; then
    note "crt0.o not found (${crt})"
else
    avr32-objdump -r "${crt}" > "${out}/crt0.rel"
    for sym in main _data _edata _end; do
        if ! grep -q "${sym}" "${out}/crt0.rel"; then
            note "crt0 is missing a relocation for ${sym}"
        fi
    done
fi

libc=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=libc.a)
if [[ ! -f ${libc} ]]; then
    note "libc.a not found (${libc})"
else
    avr32-objdump -d "${libc}" > "${out}/libc.dis"
    awk '
        function fname(line,    name) {
            if (line !~ /^[0-9a-fA-F]+ <[^>]+>:$/)
                return ""
            name = line
            sub(/^[^<]*</, "", name)
            sub(/>:$/, "", name)
            if (name ~ /^[.]/ || name ~ /^[0-9]+$/)
                return ""
            return name
        }
        {
            got = fname($0)
            if (got == "memcpy") { on = 1; next }
            if (got != "" && on) exit
        }
        on { print }
    ' "${out}/libc.dis" > "${out}/memcpy.dis"
    if [[ ! -s ${out}/memcpy.dis ]]; then
        note "libc has no memcpy disassembly"
    else
        grep -q $'\tld\.ub' "${out}/memcpy.dis" || note "UC3 memcpy has no ld.ub"
        grep -q $'\tld\.w' "${out}/memcpy.dis" || note "UC3 memcpy has no ld.w"
    fi

    awk '
        function fname(line,    name) {
            if (line !~ /^[0-9a-fA-F]+ <[^>]+>:$/)
                return ""
            name = line
            sub(/^[^<]*</, "", name)
            sub(/>:$/, "", name)
            if (name ~ /^[.]/ || name ~ /^[0-9]+$/)
                return ""
            return name
        }
        {
            got = fname($0)
            if (got == "setjmp") { on = 1; next }
            if (got != "" && on) exit
        }
        on { print }
    ' "${out}/libc.dis" > "${out}/setjmp-libc.dis"
    if [[ ! -s ${out}/setjmp-libc.dis ]]; then
        note "no libc setjmp disassembly"
    else
        grep -q $'\tstm' "${out}/setjmp-libc.dis" || note "libc setjmp does not stm the register set"
    fi
fi

libgcc=$(avr32-gcc -march=ucr2 -msoft-float -print-file-name=libgcc.a)
if [[ ! -f ${libgcc} ]]; then
    note "libgcc.a not found (${libgcc})"
else
    avr32-nm "${libgcc}" > "${out}/libgcc.nm"
    grep -q '__avr32_f64_add' "${out}/libgcc.nm" || note "libgcc is missing __avr32_f64_add"
    grep -q '__avr32_f32_add' "${out}/libgcc.nm" || note "libgcc is missing __avr32_f32_add"
fi

if [[ ${profile} == fixes || ${profile} == gcc49 || ${profile} == gcc6 ]]; then
    for march in "${arches[@]}"; do
        for opt in O0 O2 Os; do
            dis=${out}/${march}-${opt}-rmw_abs.dis
            if ! grep -Eq $'\tmems[[:space:]]+4[, ]' "${dis}"; then
                note "${dis} absolute mems is not mems 4"
            fi
        done
    done
fi

# GCC 4.4.7 compare-and-swap. A mismatch must csrf 5; stcond is what clears
# the lock when the store is attempted. The official image keeps the leak.
if [[ ${profile} == fixes ]]; then
    for opt in O0 O2 Os; do
        obj=${out}/sync-cas-${opt}.o
        dis=${out}/sync-cas-${opt}.dis
        if ! avr32-gcc -mpart=uc3a0512 -"${opt}" -c \
            "${src}/sync-cas.c" -o "${obj}"; then
            note "compare-and-swap probe failed to compile at -${opt}"
            continue
        fi
        avr32-objdump -d "${obj}" > "${dis}" || note "compare-and-swap probe failed to disassemble at -${opt}"
        require_op "${dis}" cas_word ssrf
        require_op "${dis}" cas_word stcond
        require_op "${dis}" cas_word csrf
    done
    if ! avr32-gcc -mpart=uc3a0512 -O2 \
        "${src}/sync-cas.c" -o "${out}/sync-cas.elf"; then
        note "compare-and-swap probe failed to link"
    fi
fi

if [[ ${profile} == gcc49 || ${profile} == gcc6 ]]; then
    for opt in O2 Os; do
        if ! avr32-g++ -std=c++11 -fno-exceptions -fno-rtti -mpart=uc3a0512 -"${opt}" \
            "${src}/cxx11.cpp" -o "${out}/cxx11-${opt}.elf"; then
            note "C++11 language probe failed to link at -${opt}"
        fi
        if ! avr32-g++ -std=c++11 -fexceptions -mpart=uc3a0512 -"${opt}" \
            "${src}/sjlj.cpp" -o "${out}/sjlj-${opt}.elf"; then
            note "SJLJ probe failed to link at -${opt}"
            continue
        fi
        # pipefail plus grep -q closes nm's pipe at the first match. On a
        # linked image that listing is larger than one stdio buffer, so nm
        # can die with SIGPIPE and the probe looks like it has no personality.
        nmout=${out}/sjlj-${opt}.nm
        avr32-nm "${out}/sjlj-${opt}.elf" > "${nmout}"
        if ! grep -q '__gxx_personality_sj0' "${nmout}"; then
            note "SJLJ probe at -${opt} is not using the setjmp/longjmp personality"
        fi
        if grep -q '__gxx_personality_v0' "${nmout}"; then
            note "SJLJ probe at -${opt} uses DWARF personality __gxx_personality_v0"
        fi
    done

    # Gas records lda.w as R_AVR32_32_CPENT plus R_AVR32_9W_CP, and call
    # as R_AVR32_32_CPENT plus R_AVR32_CPCALL.
    for opt in O2 Os; do
        asm=${out}/addr-pseudo-${opt}.s
        obj=${out}/addr-pseudo-${opt}.o
        if ! avr32-gcc -mpart=uc3a0512 -"${opt}" -S \
            "${src}/addr-pseudo.c" -o "${asm}"; then
            note "address pseudo probe failed to compile at -${opt}"
            continue
        fi
        if ! grep -q $'\tlda\.w\t' "${asm}"; then
            note "address pseudo probe at -${opt} does not use lda.w"
        fi
        if ! grep -q $'\tcall\t' "${asm}"; then
            note "address pseudo probe at -${opt} does not use call"
        fi
        if ! avr32-gcc -mpart=uc3a0512 -"${opt}" -c \
            "${src}/addr-pseudo.c" -o "${obj}"; then
            note "address pseudo probe failed to assemble at -${opt}"
            continue
        fi
        relocs=$(avr32-readelf -r "${obj}")
        if ! printf '%s\n' "${relocs}" | grep -q 'R_AVR32_32_CPENT'; then
            note "address pseudo probe at -${opt} has no R_AVR32_32_CPENT"
        fi
        if ! printf '%s\n' "${relocs}" | grep -q 'R_AVR32_9W_CP'; then
            note "address pseudo probe at -${opt} has no R_AVR32_9W_CP"
        fi
        if ! printf '%s\n' "${relocs}" | grep -q 'R_AVR32_CPCALL'; then
            note "address pseudo probe at -${opt} has no R_AVR32_CPCALL"
        fi
    done

    # Aligned words are ssrf/ld.w/stcond, with csrf when a compare misses.
    # Bytes and halfwords shift that word. A word exchange is xchg.
    for opt in O0 O2 Os; do
        obj=${out}/atomics-${opt}.o
        dis=${out}/atomics-${opt}.dis
        if ! avr32-gcc -mpart=uc3a0512 -"${opt}" -c \
            "${src}/atomics.c" -o "${obj}"; then
            note "atomic probe failed to compile at -${opt}"
            continue
        fi
        avr32-objdump -d "${obj}" > "${dis}" || note "atomic probe failed to disassemble at -${opt}"
        for fn in cas_word cas_byte cas_half add_byte add_half; do
            require_op "${dis}" "${fn}" ssrf
            require_op "${dis}" "${fn}" stcond
            require_op "${dis}" "${fn}" csrf
            forbid_op "${dis}" "${fn}" call
            forbid_op "${dis}" "${fn}" rcall
        done
        for fn in cas_byte cas_half add_byte add_half; do
            require_op "${dis}" "${fn}" lsr
        done
        require_op "${dis}" xchg_word xchg
        forbid_op "${dis}" xchg_word ssrf
        require_op "${dis}" add_word ssrf
        require_op "${dis}" add_word stcond
        forbid_op "${dis}" add_word call
        forbid_op "${dis}" add_word rcall
    done
    if ! avr32-gcc -mpart=uc3a0512 -O2 \
        "${src}/atomics.c" -o "${out}/atomics.elf"; then
        note "atomic probe failed to link"
    fi
    for opt in O2 Os; do
        if ! avr32-g++ -std=c++11 -fno-exceptions -fno-rtti -mpart=uc3a0512 -"${opt}" \
            "${src}/atomics.cpp" -o "${out}/atomics-cxx-${opt}.elf"; then
            note "C++11 atomic probe failed to link at -${opt}"
        fi
    done

    if [[ ${profile} == gcc6 ]]; then
        for opt in O2 Os; do
            if ! avr32-g++ -std=c++14 -fno-exceptions -fno-rtti -mpart=uc3a0512 -"${opt}" \
                "${src}/cxx14.cpp" -o "${out}/cxx14-${opt}.elf"; then
                note "C++14 language probe failed to link at -${opt}"
            fi
        done
    fi
fi

if [[ ${problems} -ne 0 ]]; then
    fail "${problems} checks failed"
fi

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

if [[ ${profile} == gcc49 && ! -f ${base}/MANIFEST ]]; then
    echo "oracle: UC3 checks passed; gcc-4.9 has no mnemonic baseline yet"
    exit 0
fi

mismatches=0
for name in "${names[@]}"; do
    [[ -f ${base}/${name}.sum ]] || fail "missing baseline ${name}.sum"
    actual=${out}/${name}.sum
    expected=${base}/${name}.sum
    # GCC 6 at -O0 keeps a source location on a nop, and that layout can
    # turn "breq; rjmp" into one "brne". The condition is the same.
    if [[ ${profile} == gcc6 && ${name} == *-O0-* ]]; then
        filtered=${out}/${name}.sum.o0
        awk 'NR == FNR { keep[$0] = 1; next }
             $2 == "nop" && !($0 in keep) { next }
             { print }' "${expected}" "${out}/${name}.sum" > "${filtered}"
        normalize() {
            awk '
                {
                    has[$1 SUBSEP $2] = 1
                    funcs[$1] = 1
                }
                END {
                    for (f in funcs) {
                        if (has[f SUBSEP "breq"] && has[f SUBSEP "rjmp"] \
                            && !has[f SUBSEP "brne"]) {
                            has[f SUBSEP "breq"] = 0
                            has[f SUBSEP "rjmp"] = 0
                            has[f SUBSEP "brne"] = 1
                        }
                        for (key in has) {
                            split(key, p, SUBSEP)
                            if (p[1] == f && has[key])
                                print p[1], p[2]
                        }
                    }
                }
            ' "$1" | sort
        }
        normalize "${expected}" > "${out}/${name}.sum.base"
        normalize "${filtered}" > "${out}/${name}.sum.act"
        expected=${out}/${name}.sum.base
        actual=${out}/${name}.sum.act
    fi
    if ! diff -u "${expected}" "${actual}"; then
        echo "oracle: mnemonic summary changed for ${name}" >&2
        mismatches=$((mismatches + 1))
    fi
done
if [[ ${mismatches} -ne 0 ]]; then
    fail "${mismatches} mnemonic summaries changed"
fi
if [[ ${profile} == gcc49 || ${profile} == gcc6 ]]; then
    echo "oracle: ${#names[@]} summaries match the gcc-4.9 baseline"
else
    echo "oracle: ${#names[@]} summaries match the 4.4.7 baseline"
fi
