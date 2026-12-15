#include "RevenantInstalld.h"
#include "RevenantRelease.h"
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <string.h>

#define INSTALLD_SUFFIX "/installd"
#define IMPORT_NAME "_CFCopySystemVersionDictionary"

typedef CFDictionaryRef (*copy_version_function)(void);

static copy_version_function system_copy_version;

static CFDictionaryRef revenant_copy_version(void)
{
    CFDictionaryRef system = system_copy_version();
    if (!system)
        return NULL;
    CFDictionaryRef replaced = revenant_installd_version_dictionary(system, revenant_release_product());
    CFRelease(system);
    return replaced;
}

static int ends_with(const char *text, const char *suffix)
{
    size_t length = strlen(text);
    size_t suffix_length = strlen(suffix);
    return length >= suffix_length && strcmp(text + length - suffix_length, suffix) == 0;
}

static int rebind_import(const struct mach_header *header, intptr_t slide, void *replacement)
{
    if (header->magic != MH_MAGIC)
        return 0;
    const struct symtab_command *symtab = NULL;
    const struct dysymtab_command *dysymtab = NULL;
    const struct segment_command *linkedit = NULL;
    const struct load_command *command = (const struct load_command *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        if (command->cmd == LC_SEGMENT) {
            const struct segment_command *segment = (const struct segment_command *)command;
            if (strcmp(segment->segname, SEG_LINKEDIT) == 0)
                linkedit = segment;
        } else if (command->cmd == LC_SYMTAB) {
            symtab = (const struct symtab_command *)command;
        } else if (command->cmd == LC_DYSYMTAB) {
            dysymtab = (const struct dysymtab_command *)command;
        }
        command = (const struct load_command *)((const uint8_t *)command + command->cmdsize);
    }
    if (!symtab || !dysymtab || !linkedit)
        return 0;

    uintptr_t base = (uintptr_t)slide + linkedit->vmaddr - linkedit->fileoff;
    const struct nlist *symbols = (const struct nlist *)(base + symtab->symoff);
    const char *strings = (const char *)(base + symtab->stroff);
    const uint32_t *indirect = (const uint32_t *)(base + dysymtab->indirectsymoff);

    int rebound = 0;
    command = (const struct load_command *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        if (command->cmd == LC_SEGMENT) {
            const struct segment_command *segment = (const struct segment_command *)command;
            const struct section *section = (const struct section *)(segment + 1);
            for (uint32_t s = 0; s < segment->nsects; s++, section++) {
                uint8_t type = section->flags & SECTION_TYPE;
                if (type != S_LAZY_SYMBOL_POINTERS && type != S_NON_LAZY_SYMBOL_POINTERS)
                    continue;
                void **slots = (void **)((uintptr_t)slide + section->addr);
                uint32_t count = section->size / sizeof(void *);
                for (uint32_t j = 0; j < count; j++) {
                    uint32_t position = section->reserved1 + j;
                    if (position >= dysymtab->nindirectsyms)
                        break;
                    uint32_t index = indirect[position];
                    if (index == INDIRECT_SYMBOL_LOCAL || index == INDIRECT_SYMBOL_ABS || index >= symtab->nsyms)
                        continue;
                    if (strcmp(strings + symbols[index].n_un.n_strx, IMPORT_NAME) != 0)
                        continue;
                    slots[j] = replacement;
                    rebound++;
                }
            }
        }
        command = (const struct load_command *)((const uint8_t *)command + command->cmdsize);
    }
    return rebound;
}

__attribute__((constructor)) static void revenant_installd_start(void)
{
    const char *path = _dyld_get_image_name(0);
    if (!path || !ends_with(path, INSTALLD_SUFFIX))
        return;
    system_copy_version = (copy_version_function)dlsym(RTLD_DEFAULT, "CFCopySystemVersionDictionary");
    if (!system_copy_version)
        return;
    rebind_import(_dyld_get_image_header(0), _dyld_get_image_vmaddr_slide(0), (void *)revenant_copy_version);
}
