/* Linked with -std=c++14 -fno-exceptions -fno-rtti. */

constexpr int square(int x)
{
    return x * x;
}

auto twice(int x)
{
    return x + x;
}

int main()
{
    auto add = [](auto a, auto b) { return a + b; };
    int mask = 0b1010'0101;
    return add(twice(square(2)), mask);
}
