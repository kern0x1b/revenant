// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "foundation/file_page_cache.hpp"

#include <algorithm>
#include <chrono>
#include <cerrno>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <span>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/clonefile.h>
#include <sys/fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#if defined(__APPLE__)
#define st_atim st_atimespec
#define st_mtim st_mtimespec
#define st_ctim st_ctimespec
#endif

using namespace emulator;

namespace {

int failures = 0;

void check(bool condition, const char* expression, int line)
{
    if (condition)
        return;
    ++failures;
    std::fprintf(stderr, "shared_file_clone_test.cpp:%d: check failed: %s\n",
        line, expression);
}

#define CHECK(expression) check((expression), #expression, __LINE__)

bool write_source(const std::filesystem::path& path,
    std::span<const std::byte> bytes, mode_t mode)
{
    const auto descriptor =
        ::open(path.c_str(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (descriptor < 0)
        return false;
    std::size_t offset = 0;
    while (offset < bytes.size()) {
        const auto count = ::write(descriptor,
            reinterpret_cast<const char*>(bytes.data() + offset),
            bytes.size() - offset);
        if (count == 0) {
            static_cast<void>(::close(descriptor));
            return false;
        }
        if (count < 0) {
            if (errno == EINTR)
                continue;
            static_cast<void>(::close(descriptor));
            return false;
        }
        offset += static_cast<std::size_t>(count);
    }
    const bool permissions_set = ::fchmod(descriptor, mode) == 0;
    return ::close(descriptor) == 0 && permissions_set;
}

GuestFileGeneration generation_of(const std::filesystem::path& path)
{
    struct stat file_stat { };
    if (::stat(path.c_str(), &file_stat) != 0)
        return { };
    return GuestFileGeneration { static_cast<std::uint64_t>(file_stat.st_dev),
        static_cast<std::uint64_t>(file_stat.st_ino),
        static_cast<std::uint64_t>(file_stat.st_size),
        static_cast<std::int64_t>(file_stat.st_mtim.tv_sec),
        static_cast<std::int64_t>(file_stat.st_mtim.tv_nsec),
        static_cast<std::int64_t>(file_stat.st_ctim.tv_sec),
        static_cast<std::int64_t>(file_stat.st_ctim.tv_nsec) };
}

#if defined(F_LOG2PHYS)
std::int64_t physical_offset(int descriptor, off_t file_offset)
{
    struct log2phys location { };
    if (::lseek(descriptor, file_offset, SEEK_SET) < 0 ||
        ::fcntl(descriptor, F_LOG2PHYS, &location) != 0) {
        return -1;
    }
    return static_cast<std::int64_t>(location.l2p_devoffset);
}
#endif

std::filesystem::path foreign_regular_file(const std::filesystem::path& scratch)
{
    struct stat scratch_stat { };
    if (::stat(scratch.c_str(), &scratch_stat) != 0)
        return { };
    std::error_code error;
    for (const auto& entry :
        std::filesystem::directory_iterator("/Volumes", error)) {
        if (error)
            return { };
        struct stat volume_stat { };
        if (::stat(entry.path().c_str(), &volume_stat) != 0 ||
            !S_ISDIR(volume_stat.st_mode) ||
            volume_stat.st_dev == scratch_stat.st_dev) {
            continue;
        }
        const auto file = entry.path() /
            ("revenant-clone-test-" + std::to_string(::getpid()));
        std::vector<std::byte> bytes(4096U);
        for (std::size_t index = 0; index < bytes.size(); ++index) {
            bytes[index] = static_cast<std::byte>(index & 0xffU);
        }
        if (write_source(file, bytes, 0600))
            return file;
    }
    return { };
}

}

int main(int argc, char** argv)
{
    if (argc != 2) {
        std::fprintf(stderr, "usage: shared_file_clone_test <scratch>\n");
        return 1;
    }

    const std::filesystem::path folder = std::filesystem::path { argv[1] } /
        ("clone-" + std::to_string(::getpid()));
    std::error_code error;
    std::filesystem::create_directories(folder, error);
    if (error) {
        std::fprintf(stderr, "cannot create %s: %s\n", folder.c_str(),
            error.message().c_str());
        return 1;
    }

    for (const mode_t mode : { mode_t { 0600 }, mode_t { 0444 } }) {
        const auto source =
            folder / ("source-" + std::to_string(mode) + ".bin");
        constexpr std::uint64_t source_size = 1024U * 1024U;
        std::vector<std::byte> bytes(source_size);
        const auto seed = static_cast<std::uint64_t>(::getpid()) ^
            static_cast<std::uint64_t>(
                std::chrono::steady_clock::now().time_since_epoch().count()) ^
            mode;
        for (std::size_t index = 0; index < bytes.size(); ++index) {
            bytes[index] =
                static_cast<std::byte>((index * 131U + seed) & 0xffU);
        }
        CHECK(write_source(source, bytes, mode));
        CHECK(shared_file_source_is_clonable(
            source, shared_immutable_artifact_root()));
        const auto generation = generation_of(source);
        CHECK(generation.file_size == source_size);
        const auto identity = sha256_file(source);
        CHECK(identity.has_value());

        auto view = identity ? ImmutableFileView::open(
                                   source, generation, *identity, source_size)
                             : nullptr;
        CHECK(view != nullptr);
        if (view) {
            CHECK(view->size() == source_size);
            CHECK(std::equal(view->bytes().begin(), view->bytes().end(),
                bytes.begin()));
            CHECK(view->backing_path() != source);
#if defined(F_LOG2PHYS)
            const auto source_descriptor =
                ::open(source.c_str(), O_RDONLY | O_CLOEXEC);
            const auto backing_descriptor =
                ::open(view->backing_path().c_str(), O_RDONLY | O_CLOEXEC);
            CHECK(source_descriptor >= 0 && backing_descriptor >= 0);
            if (source_descriptor >= 0 && backing_descriptor >= 0) {
                for (const off_t offset : { off_t { 4096 }, off_t { 65536 },
                         off_t { 524288 } }) {
                    const auto original =
                        physical_offset(source_descriptor, offset);
                    const auto cloned =
                        physical_offset(backing_descriptor, offset);
                    CHECK(original >= 0 && cloned >= 0);
                    CHECK(original == cloned);
                }
                static_cast<void>(::close(source_descriptor));
                static_cast<void>(::close(backing_descriptor));
            }
#endif
            const auto backing_path = view->backing_path();
            view.reset();
            std::filesystem::remove(backing_path, error);
            error.clear();
        }
    }
    const auto foreign = foreign_regular_file(folder);
    CHECK(!foreign.empty());
    if (!foreign.empty()) {
        CHECK(!shared_file_source_is_clonable(
            foreign, shared_immutable_artifact_root()));
        std::filesystem::remove(foreign, error);
        error.clear();
    }

    const auto tree_source = folder / "tree-source";
    const auto tree_destination = folder / "tree-clone";
    std::filesystem::create_directories(tree_source / "inner", error);
    CHECK(!error);
    std::vector<std::byte> tree_bytes(1024U * 1024U);
    const auto tree_seed = static_cast<std::uint64_t>(::getpid()) ^
        static_cast<std::uint64_t>(
            std::chrono::steady_clock::now().time_since_epoch().count()) ^
        0x54U;
    for (std::size_t index = 0; index < tree_bytes.size(); ++index) {
        tree_bytes[index] =
            static_cast<std::byte>((index * 17U + tree_seed) & 0xffU);
    }
    CHECK(write_source(tree_source / "inner" / "payload.bin", tree_bytes, 0600));
    CHECK(::clonefile(tree_source.c_str(), tree_destination.c_str(), 0) == 0);
#if defined(F_LOG2PHYS)
    const auto tree_original = ::open(
        (tree_source / "inner" / "payload.bin").c_str(), O_RDONLY | O_CLOEXEC);
    const auto tree_cloned = ::open(
        (tree_destination / "inner" / "payload.bin").c_str(),
        O_RDONLY | O_CLOEXEC);
    CHECK(tree_original >= 0 && tree_cloned >= 0);
    if (tree_original >= 0 && tree_cloned >= 0) {
        for (const off_t offset : { off_t { 4096 }, off_t { 65536 },
                 off_t { 524288 } }) {
            const auto original = physical_offset(tree_original, offset);
            const auto cloned = physical_offset(tree_cloned, offset);
            CHECK(original >= 0 && cloned >= 0);
            CHECK(original == cloned);
        }
        static_cast<void>(::close(tree_original));
        static_cast<void>(::close(tree_cloned));
    }
#endif
    CHECK(::clonefile("/dev", (folder / "foreign").c_str(), 0) != 0);
    std::filesystem::remove_all(folder, error);

    if (failures == 0)
        std::puts("shared_file_clone_test: ok");
    return failures == 0 ? 0 : 1;
}
