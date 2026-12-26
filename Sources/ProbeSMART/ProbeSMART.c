#include "ProbeSMART.h"

#if defined(__APPLE__)
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <string.h>

// The IOKit NVMe SMART interface is optional and is not declared in the public SDK.
// ABI prefix and interface UUIDs adapted from Stats (MIT), Modules/Disk/header.h
// and readers.swift. See the third-party notices. No other method slots are used.
typedef struct {
    IUNKNOWN_C_GUTS;
    UInt16 version;
    UInt16 revision;
    IOReturn (*readHealth)(void *self, void *healthPage);
} MCHealthReader;

typedef struct {
    _Alignas(16) uint8_t bytes[512];
} MCHealthPage;
_Static_assert(sizeof(MCHealthPage) == 512, "NVMe SMART health information length");
_Static_assert(offsetof(MCHealthReader, readHealth) == 40, "Unexpected IOKit interface layout");

static bool property_is_true(io_registry_entry_t entry, CFStringRef key) {
    CFTypeRef value = IORegistryEntryCreateCFProperty(entry, key, kCFAllocatorDefault, 0);
    if (!value) return false;
    bool result = CFEqual(value, kCFBooleanTrue);
    CFRelease(value);
    return result;
}

static bool read_from_plugin(io_service_t device, MCHealthPage *page) {
    if (!property_is_true(device, CFSTR("NVMe SMART Capable"))) return false;
    CFUUIDRef client = CFUUIDCreateFromString(NULL, CFSTR("AA0FA6F9-C2D6-457F-B10B-59A13253292F"));
    CFUUIDRef iid = CFUUIDCreateFromString(NULL, CFSTR("CCD1DB19-FD9A-4DAF-BF95-12454B230AB6"));
    IOCFPlugInInterface **plugin = NULL;
    SInt32 score = 0;
    bool readOK = false;
    if (client && iid &&
        IOCreatePlugInInterfaceForService(device, client, kIOCFPlugInInterfaceID, &plugin, &score) == kIOReturnSuccess &&
        plugin && *plugin && (*plugin)->QueryInterface) {
        void *raw = NULL;
        if ((*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(iid), &raw) == 0 && raw) {
            MCHealthReader **reader = (MCHealthReader **)raw;
            if (*reader && (*reader)->Release) {
                if ((*reader)->readHealth) {
                    readOK = ((*reader)->readHealth(reader, page) == kIOReturnSuccess);
                }
                (*reader)->Release(reader);
            }
        }
    }
    if (plugin && *plugin) IODestroyPlugInInterface(plugin);
    if (client) CFRelease(client);
    if (iid) CFRelease(iid);
    return readOK;
}
#endif

bool mc_copy_nvme_health(const char *bsdName, uint8_t *output, size_t count) {
#if defined(__APPLE__)
    // The caller also requires an internal, physical disk in diskutil info.
    if (!output || count != sizeof(MCHealthPage) || !bsdName || strncmp(bsdName, "disk", 4)) return false;
    const size_t digits = strspn(bsdName + 4, "0123456789");
    if (!digits || digits > 4 || bsdName[4 + digits] != '\0') return false;
    CFMutableDictionaryRef match = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName);
    if (!match) return false;
    io_registry_entry_t entry = IOServiceGetMatchingService(kIOMainPortDefault, match);
    if (!entry) return false;
    bool success = false;
    if (property_is_true(entry, CFSTR("Whole"))) {
        for (size_t level = 0; level < 12; ++level) {
            if (IOObjectConformsTo(entry, "IOBlockStorageDevice")) {
                MCHealthPage page = {0};
                if (read_from_plugin(entry, &page)) {
                    memcpy(output, page.bytes, sizeof(page.bytes));
                    success = true;
                }
                break;
            }
            io_registry_entry_t next = 0;
            if (IORegistryEntryGetParentEntry(entry, kIOServicePlane, &next) != kIOReturnSuccess || !next) break;
            IOObjectRelease(entry);
            entry = next;
        }
    }
    IOObjectRelease(entry);
    return success;
#else
    (void)bsdName;
    (void)output;
    (void)count;
    return false;
#endif
}
