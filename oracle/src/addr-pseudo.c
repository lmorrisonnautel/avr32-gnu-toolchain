/* A direct call and an address load.  The compiler must print these as
   the call and lda.w pseudos.  Gas turns those into the constant-pool
   relocations the linker already relaxes, so a .long is never the only
   thing that names the symbol.  */
extern int callee (int *);
extern int object;

int
caller (void)
{
  return callee (&object);
}
