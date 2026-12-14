#include "RevenantRelease.h"
#include <mach-o/loader.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define COMMAND_BUFFER 256

static void require(int value, const char *label)
{
    if (!value) {
        fprintf(stderr, "%s\n", label);
        exit(1);
    }
}

static void check_parse(void)
{
    require(revenant_encode_version(6, 1, 3) == 0x00060103, "encode 6.1.3");
    require(revenant_encode_version(26, 2, 0) == 0x001a0200, "encode 26.2");
    require(revenant_parse_version("26.2") == revenant_encode_version(26, 2, 0), "parse 26.2");
    require(revenant_parse_version("6.1.3") == revenant_encode_version(6, 1, 3), "parse 6.1.3");
    require(revenant_parse_version("7") == revenant_encode_version(7, 0, 0), "parse a bare major");
    require(revenant_parse_version("") == 0, "parse empty");
    require(revenant_parse_version("6.1.3") > revenant_parse_version("6.1.2"), "patch orders");
    require(revenant_parse_version("26.0.0") > revenant_parse_version("6.1.3"), "major orders");
}

static void check_plist(void)
{
    const char *plist = "<plist><dict>\n\t<key>BuildID</key>\n\t<string>E5C5</string>\n\t<key>ProductBuildVersion</key>\n\t<string>10B329</string>\n\t<key>ProductVersion</key>\n\t<string>6.1.3</string>\n</dict></plist>";
    char value[32];
    require(revenant_plist_string(plist, "ProductVersion", value, sizeof value) == 1, "plist product found");
    require(strcmp(value, "6.1.3") == 0, "plist product value");
    require(revenant_plist_string(plist, "ProductBuildVersion", value, sizeof value) == 1, "plist build found");
    require(strcmp(value, "10B329") == 0, "plist build value");
    require(revenant_plist_string(plist, "ProductName", value, sizeof value) == 0, "plist absent key");
    char small[4];
    require(revenant_plist_string(plist, "ProductVersion", small, sizeof small) == 0, "plist value too long is refused");
}

static size_t build_64(uint8_t *buffer, const uint32_t *commands, size_t count)
{
    memset(buffer, 0, COMMAND_BUFFER);
    struct mach_header_64 *header = (struct mach_header_64 *)buffer;
    header->magic = MH_MAGIC_64;
    header->ncmds = (uint32_t)count;
    size_t offset = sizeof(struct mach_header_64);
    for (size_t index = 0; index < count; index++) {
        memcpy(buffer + offset, &commands[index * 4], 4 * sizeof(uint32_t));
        offset += 4 * sizeof(uint32_t);
    }
    header->sizeofcmds = (uint32_t)(offset - sizeof(struct mach_header_64));
    return offset;
}

static void check_macho(void)
{
    uint8_t buffer[COMMAND_BUFFER];
    uint32_t min_ios[4] = {LC_VERSION_MIN_IPHONEOS, 16, 0x00060000, 0x001a0200};
    build_64(buffer, min_ios, 1);
    require(revenant_macho_sdk(buffer) == 0x001a0200, "LC_VERSION_MIN_IPHONEOS sdk");

    uint32_t build_ios_full[6] = {LC_BUILD_VERSION, 24, 2, 0x00060000, 0x001a0200, 0};
    memcpy(buffer + sizeof(struct mach_header_64), build_ios_full, sizeof build_ios_full);
    struct mach_header_64 *header = (struct mach_header_64 *)buffer;
    header->magic = MH_MAGIC_64;
    header->ncmds = 1;
    header->sizeofcmds = sizeof build_ios_full;
    require(revenant_macho_sdk(buffer) == 0x001a0200, "LC_BUILD_VERSION iOS sdk");

    uint32_t build_macos[6] = {LC_BUILD_VERSION, 24, 1, 0x001a0000, 0x001a0200, 0};
    memcpy(buffer + sizeof(struct mach_header_64), build_macos, sizeof build_macos);
    require(revenant_macho_sdk(buffer) == 0, "LC_BUILD_VERSION for macOS is ignored");

    uint32_t macos_min[4] = {LC_VERSION_MIN_MACOSX, 16, 0x000a0f00, 0x001a0200};
    build_64(buffer, macos_min, 1);
    require(revenant_macho_sdk(buffer) == 0, "LC_VERSION_MIN_MACOSX is ignored");

    uint32_t later[8] = {LC_SEGMENT_64, 16, 0, 0, LC_VERSION_MIN_IPHONEOS, 16, 0x00060000, 0x00060103};
    build_64(buffer, later, 2);
    require(revenant_macho_sdk(buffer) == 0x00060103, "a later load command is walked");

    uint32_t none[4] = {LC_SEGMENT_64, 16, 0, 0};
    build_64(buffer, none, 1);
    require(revenant_macho_sdk(buffer) == 0, "no version command has no sdk");

    uint32_t truncated[4] = {LC_VERSION_MIN_IPHONEOS, 200, 0, 0x001a0200};
    build_64(buffer, truncated, 1);
    require(revenant_macho_sdk(buffer) == 0, "a command past the end is refused");

    build_64(buffer, min_ios, 1);
    buffer[0] = 0;
    require(revenant_macho_sdk(buffer) == 0, "a bad magic is refused");
    require(revenant_macho_sdk(NULL) == 0, "a missing image is refused");

    uint8_t small[COMMAND_BUFFER];
    memset(small, 0, sizeof small);
    struct mach_header *header32 = (struct mach_header *)small;
    header32->magic = MH_MAGIC;
    header32->ncmds = 1;
    uint32_t min32[4] = {LC_VERSION_MIN_IPHONEOS, 16, 0x00060103, 0x001a0200};
    memcpy(small + sizeof(struct mach_header), min32, sizeof min32);
    header32->sizeofcmds = sizeof min32;
    require(revenant_macho_sdk(small) == 0x001a0200, "a 32-bit image records its sdk");
}

static void check_choice(void)
{
    uint32_t device = revenant_parse_version("6.1.3");
    require(revenant_chooses_release(revenant_parse_version("26.2"), device) == 1, "a newer sdk takes the release");
    require(revenant_chooses_release(revenant_parse_version("6.1.3"), device) == 0, "the device's own sdk keeps the real release");
    require(revenant_chooses_release(revenant_parse_version("6.0"), device) == 0, "an older sdk keeps the real release");
    require(revenant_chooses_release(0, device) == 0, "no sdk keeps the real release");
}

static void check_process(void)
{
    require(revenant_process_uses_release() == 0, "a macOS test binary keeps its real release");
    require(revenant_process_version() == revenant_parse_version(revenant_process_product()), "process version matches its product string");
    require(strlen(revenant_process_build()) > 0, "process build is read");
}

int main(void)
{
    check_parse();
    check_plist();
    check_macho();
    check_choice();
    check_process();
    return 0;
}
