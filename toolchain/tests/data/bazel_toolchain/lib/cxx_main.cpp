#include <string>

int main(int argc, char **argv)
{
    std::string *name = new std::string(argv[0]);
    name->append(argc, '.');
    const bool grown = !name->empty();
    delete name;
    return grown ? 0 : 1;
}
