/* Linked with -std=c++11 -fno-exceptions -fno-rtti. */

struct Box {
    int value;
    Box() : value(0) {}
    Box(Box&& other) : value(other.value) { other.value = 0; }
};

constexpr int square(int x)
{
    return x * x;
}

int main()
{
    auto scale = [](int x) { return x * 2; };
    constexpr int four = square(2);
    int values[] = {1, 2, 3};
    int sum = 0;
    for (auto value : values)
        sum += value;
    Box source;
    source.value = four + sum;
    Box moved(static_cast<Box&&>(source));
    return scale(moved.value);
}
