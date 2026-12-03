/* Lock-free C11 atomics. Words use ssrf/ld.w/stcond. A failed compare
   clears the lock with csrf. Bytes and halfwords do that on the aligned
   word and shift the field out, so the sequence also contains lsr.
   A word exchange is the xchg instruction. */

/* GCC 4.9 and 6.5 fold __atomic_always_lock_free and then reject that
   bound on a file-scope array, because the call is not an integer
   constant expression. Inside a function the folded true result is
   accepted, and a folded false result is still a negative size. */

int
lockfree_sizes (void)
{
  char avr32_lockfree_1[__atomic_always_lock_free (1, 0) ? 1 : -1];
  char avr32_lockfree_2[__atomic_always_lock_free (2, 0) ? 1 : -1];
  char avr32_lockfree_4[__atomic_always_lock_free (4, 0) ? 1 : -1];

  return (int) (sizeof avr32_lockfree_1 + sizeof avr32_lockfree_2
                + sizeof avr32_lockfree_4);
}

int
cas_word (int *p, int *expected, int desired)
{
  return __atomic_compare_exchange_n (p, expected, desired, 0,
                                      __ATOMIC_SEQ_CST, __ATOMIC_RELAXED);
}

int
cas_byte (unsigned char *p, unsigned char *expected, unsigned char desired)
{
  return __atomic_compare_exchange_n (p, expected, desired, 0,
                                      __ATOMIC_ACQUIRE, __ATOMIC_RELAXED);
}

int
cas_half (unsigned short *p, unsigned short *expected, unsigned short desired)
{
  return __atomic_compare_exchange_n (p, expected, desired, 1,
                                      __ATOMIC_RELEASE, __ATOMIC_RELAXED);
}

int
xchg_word (int *p, int next)
{
  return __atomic_exchange_n (p, next, __ATOMIC_ACQ_REL);
}

int
add_word (int *p, int n)
{
  return __atomic_fetch_add (p, n, __ATOMIC_RELAXED);
}

unsigned char
add_byte (unsigned char *p, unsigned char n)
{
  return __atomic_fetch_add (p, n, __ATOMIC_SEQ_CST);
}

unsigned short
add_half (unsigned short *p, unsigned short n)
{
  return __atomic_fetch_or (p, n, __ATOMIC_ACQ_REL);
}

int
load_word (int *p)
{
  return __atomic_load_n (p, __ATOMIC_SEQ_CST);
}

void
store_byte (unsigned char *p, unsigned char v)
{
  __atomic_store_n (p, v, __ATOMIC_RELEASE);
}

int
main (void)
{
  int w = 0;
  unsigned short h = 0;
  unsigned char b = 0;
  int ew = 0;
  unsigned short eh = 0;
  unsigned char eb = 0;

  cas_word (&w, &ew, 1);
  cas_half (&h, &eh, 1);
  cas_byte (&b, &eb, 1);
  xchg_word (&w, 2);
  add_word (&w, 3);
  add_half (&h, 4);
  add_byte (&b, 5);
  store_byte (&b, 6);
  return load_word (&w) + h + b + lockfree_sizes ();
}
