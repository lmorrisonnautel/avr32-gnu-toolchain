/*
 * Bug 11763: reorg treated a same-number register with a different mode as
 * the definition it was searching for. This function is here so that pass
 * still has to compile, and so its mnemonic set is part of the baseline.
 */
int reorg_mix(int a, long long b)
{
    volatile int sink = a;
    if (b > 0)
        sink = (int)(b + a);
    else
        sink = a - 1;
    return sink;
}
