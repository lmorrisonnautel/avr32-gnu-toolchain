/*
 * -O2 and -Os on GCC 4.4.7 ICE in final_scan_insn for this builtin.
 * The corpus compiles it at -O0 only.
 */
void jump(void)
{
    void *buf[5];

    if (__builtin_setjmp(buf))
        return;
    __builtin_longjmp(buf, 1);
}
