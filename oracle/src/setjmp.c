void jump(void *buf)
{
    if (__builtin_setjmp(buf))
        return;
    __builtin_longjmp(buf, 1);
}
