/* Interrupt handlers must return with rete, not a normal epilogue. */
static volatile int tick;

void ordinary(void)
{
    tick = tick + 1;
}

void __attribute__((interrupt("FULL"))) isr_full(void)
{
    tick = tick + 1;
}

void __attribute__((interrupt("HALF"))) isr_half(void)
{
    tick = tick + 1;
}

void __attribute__((interrupt("NONE"))) isr_none(void)
{
    tick = tick + 1;
}
