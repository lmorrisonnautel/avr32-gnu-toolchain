/* Constant word address in the RMW immediate range. Bug  const-int addressing. */
void set_bit(void)
{
    __builtin_mems((int *)4, 1);
}
