#ifndef REVENANT_RELEASE_H
#define REVENANT_RELEASE_H

#include <stddef.h>
#include <stdint.h>

uint32_t revenant_encode_version(unsigned major, unsigned minor, unsigned patch);
uint32_t revenant_parse_version(const char *text);
int revenant_plist_string(const char *plist, const char *key, char *out, size_t size);
uint32_t revenant_macho_sdk(const void *image);
int revenant_chooses_release(uint32_t sdk, uint32_t device);

uint32_t revenant_process_version(void);
int revenant_process_uses_release(void);
const char *revenant_process_product(void);
const char *revenant_process_build(void);
const char *revenant_release_product(void);

#endif
