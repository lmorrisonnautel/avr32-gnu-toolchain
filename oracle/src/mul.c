/* ucr2nomul must call a helper. A mul opcode there is a broken port. */
int mul_ints(int a, int b)
{
    return a * b;
}
