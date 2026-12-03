/* __sync_val_compare_and_swap must clear the lock bit when the compare misses. */
int
cas_word (int *p, int expected, int desired)
{
  return __sync_val_compare_and_swap (p, expected, desired);
}

int
main (void)
{
  int w = 0;
  return cas_word (&w, 0, 1);
}
