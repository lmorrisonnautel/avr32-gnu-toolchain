/* Integer calls. The baseline records the registers this compiler saves. */
int leaf_add(int a, int b, int c, int d)
{
    volatile int sink = a + b + c + d;
    return sink;
}

int many(int a)
{
    int b0 = a + 1;
    int b1 = b0 + 1;
    int b2 = b1 + 1;
    int b3 = b2 + 1;
    int b4 = b3 + 1;
    int b5 = b4 + 1;
    int b6 = b5 + 1;
    int b7 = b6 + 1;
    int b8 = b7 + 1;
    return leaf_add(b0, b4, b8, a);
}
