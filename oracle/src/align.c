struct __attribute__((packed)) odd_int {
    char c;
    int i;
};

int read_odd(struct odd_int *p)
{
    return p->i;
}

int copy_odd(unsigned char *dst, unsigned char *src)
{
    __builtin_memcpy(dst + 1, src + 1, 4);
    return dst[1];
}
