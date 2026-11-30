/*
 * A cast integer such as (int *)4 is put in a register and this compiler
 * ICEs. An rmw_addressable symbol is the form that emits mems.
 */
int __attribute__((rmw_addressable)) flag;

void set_bit(void)
{
    __builtin_mems(&flag, 1);
}
