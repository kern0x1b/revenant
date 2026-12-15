#include "RevenantRelease.h"
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>

#define REVENANT_SYSTEM_VERSION_PLIST "/System/Library/CoreServices/SystemVersion.plist"
#define REVENANT_PLATFORM_IOS 2
#define REVENANT_STRING_SIZE 32

#ifndef LC_BUILD_VERSION
#define LC_BUILD_VERSION 0x32
#endif
#ifndef LC_VERSION_MIN_IPHONEOS
#define LC_VERSION_MIN_IPHONEOS 0x25
#endif

static pthread_once_t process_once = PTHREAD_ONCE_INIT;
static int process_release;
static uint32_t process_version;
static char process_product[REVENANT_STRING_SIZE];
static char process_build[REVENANT_STRING_SIZE];

static unsigned parse_component(const char **cursor)
{
    unsigned value = 0;
    while (**cursor >= '0' && **cursor <= '9') {
        value = value * 10 + (unsigned)(**cursor - '0');
        (*cursor)++;
    }
    return value;
}

uint32_t revenant_encode_version(unsigned major, unsigned minor, unsigned patch)
{
    return ((major & 0xffff) << 16) | ((minor & 0xff) << 8) | (patch & 0xff);
}

uint32_t revenant_parse_version(const char *text)
{
    const char *cursor = text;
    unsigned major = parse_component(&cursor);
    unsigned minor = 0;
    unsigned patch = 0;
    if (*cursor == '.') {
        cursor++;
        minor = parse_component(&cursor);
        if (*cursor == '.') {
            cursor++;
            patch = parse_component(&cursor);
        }
    }
    return revenant_encode_version(major, minor, patch);
}

int revenant_plist_string(const char *plist, const char *key, char *out, size_t size)
{
    char tag[REVENANT_STRING_SIZE + 16];
    if (snprintf(tag, sizeof tag, "<key>%s</key>", key) >= (int)sizeof tag)
        return 0;
    const char *found = strstr(plist, tag);
    if (found == NULL)
        return 0;
    found = strstr(found, "<string>");
    if (found == NULL)
        return 0;
    found += strlen("<string>");
    const char *close = strstr(found, "</string>");
    if (close == NULL || (size_t)(close - found) >= size)
        return 0;
    memcpy(out, found, (size_t)(close - found));
    out[close - found] = '\0';
    return 1;
}

uint32_t revenant_macho_sdk(const void *image)
{
    if (image == NULL)
        return 0;
    const struct mach_header *header = image;
    size_t header_size;
    if (header->magic == MH_MAGIC_64)
        header_size = sizeof(struct mach_header_64);
    else if (header->magic == MH_MAGIC)
        header_size = sizeof(struct mach_header);
    else
        return 0;
    const uint8_t *cursor = (const uint8_t *)image + header_size;
    const uint8_t *end = cursor + header->sizeofcmds;
    for (uint32_t index = 0; index < header->ncmds; index++) {
        if ((size_t)(end - cursor) < sizeof(struct load_command))
            return 0;
        const struct load_command *command = (const struct load_command *)cursor;
        if (command->cmdsize < sizeof(struct load_command) || (size_t)(end - cursor) < command->cmdsize)
            return 0;
        if (command->cmd == LC_VERSION_MIN_IPHONEOS && command->cmdsize >= sizeof(struct version_min_command))
            return ((const struct version_min_command *)command)->sdk;
        if (command->cmd == LC_BUILD_VERSION && command->cmdsize >= sizeof(struct build_version_command)) {
            const struct build_version_command *build = (const struct build_version_command *)command;
            if (build->platform == REVENANT_PLATFORM_IOS)
                return build->sdk;
        }
        cursor += command->cmdsize;
    }
    return 0;
}

int revenant_chooses_release(uint32_t sdk, uint32_t device)
{
    return sdk > device;
}

static void copy_string(char *out, const char *text)
{
    strncpy(out, text, REVENANT_STRING_SIZE - 1);
    out[REVENANT_STRING_SIZE - 1] = '\0';
}

static void choose_process(void)
{
    char plist[4096];
    char device_product[REVENANT_STRING_SIZE] = "";
    char device_build[REVENANT_STRING_SIZE] = "";
    FILE *file = fopen(REVENANT_SYSTEM_VERSION_PLIST, "r");
    if (file != NULL) {
        size_t length = fread(plist, 1, sizeof plist - 1, file);
        fclose(file);
        plist[length] = '\0';
        revenant_plist_string(plist, "ProductVersion", device_product, sizeof device_product);
        revenant_plist_string(plist, "ProductBuildVersion", device_build, sizeof device_build);
    }
    uint32_t device = revenant_parse_version(device_product);
    uint32_t sdk = revenant_macho_sdk(_dyld_get_image_header(0));
    process_release = revenant_chooses_release(sdk, device);
    if (process_release) {
        copy_string(process_product, REVENANT_RELEASE);
        copy_string(process_build, REVENANT_RELEASE_BUILD);
    } else {
        copy_string(process_product, device_product);
        copy_string(process_build, device_build);
    }
    process_version = revenant_parse_version(process_product);
}

uint32_t revenant_process_version(void)
{
    pthread_once(&process_once, choose_process);
    return process_version;
}

int revenant_process_uses_release(void)
{
    pthread_once(&process_once, choose_process);
    return process_release;
}

const char *revenant_process_product(void)
{
    pthread_once(&process_once, choose_process);
    return process_product;
}

const char *revenant_process_build(void)
{
    pthread_once(&process_once, choose_process);
    return process_build;
}

const char *revenant_release_product(void)
{
    return REVENANT_RELEASE;
}
