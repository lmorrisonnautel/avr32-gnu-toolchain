extern void other();

struct Guard {
    ~Guard();
};

Guard::~Guard() {}

int nested()
{
    Guard g;
    other();
    throw 1;
}

int handler()
{
    try {
        return nested();
    } catch (int e) {
        return e;
    }
}
