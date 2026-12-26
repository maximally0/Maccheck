#ifndef MACCHECK_SMART_H
#define MACCHECK_SMART_H
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

/// Reads the NVMe SMART health page for a specific internal whole disk.
/// Returns false for any unsupported device or interface. Never modifies the drive.
bool mc_copy_nvme_health(const char *bsdName, uint8_t *output, size_t count);
#endif
