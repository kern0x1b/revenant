// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include <cerrno>
#include <cstdio>
#include <cstring>

#include <sys/clonefile.h>

int main(int argc, char** argv)
{
    if (argc != 3) {
        std::fprintf(stderr, "usage: tree_clone <source> <destination>\n");
        return 2;
    }
    if (::clonefile(argv[1], argv[2], 0) != 0) {
        std::fprintf(stderr, "clonefile(%s, %s): %s\n", argv[1], argv[2],
            std::strerror(errno));
        return 1;
    }
    return 0;
}
