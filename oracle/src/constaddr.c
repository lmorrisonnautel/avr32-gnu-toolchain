/* Absolute address. The const-int RMW fix must still accept this form. */
int load_abs(void)
{
    return *(volatile int *)0x100;
}
