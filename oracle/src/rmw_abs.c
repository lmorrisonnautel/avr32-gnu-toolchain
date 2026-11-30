/* Absolute mems address. The fixes compiler must emit mems 4, 0x1. */
void set_abs(void)
{
    __builtin_mems((int *)4, 1);
}
