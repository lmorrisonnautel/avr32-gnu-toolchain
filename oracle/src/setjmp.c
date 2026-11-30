/*
 * The unpatched 4.4.7 compiler ICEs on this builtin at -O2 and -Os.
 * The fixes image must compile it at every level and finish with mov pc.
 */
void jump(void)
{
    void *buf[5];

    if (__builtin_setjmp(buf))
        return;
    __builtin_longjmp(buf, 1);
}
