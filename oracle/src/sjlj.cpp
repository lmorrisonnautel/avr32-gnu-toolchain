/* Linked with -std=c++11 -fexceptions. One throw and one catch. */

int main()
{
    try {
        throw 1;
    } catch (int value) {
        return value == 1 ? 0 : 1;
    }
}
