/* C++11 std::atomic on the same lock-free sizes. */
#include <atomic>

int
main ()
{
  std::atomic<int> word (0);
  std::atomic<unsigned short> half (0);
  std::atomic<unsigned char> byte (0);
  int expected = 0;

  word.compare_exchange_strong (expected, 1);
  half.fetch_add (1);
  byte.fetch_or (1);
  return word.load () + half.load () + byte.load ();
}
