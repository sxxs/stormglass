#include "CSampler.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <math.h>
#include <stddef.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#include <pthread.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <unistd.h>

// MARK: time

static mach_timebase_info_data_t timebase;
static int (*coalitionUsage)(uint64_t, void *, size_t);
static int (*responsiblePid)(int);
static mach_port_t host;
static pthread_once_t once = PTHREAD_ONCE_INIT;

static void setUp(void) {
    mach_timebase_info(&timebase);
    // Neither symbol has a public header, so a later macOS may drop them without notice.
    coalitionUsage = dlsym(RTLD_DEFAULT, "coalition_info_resource_usage");
    responsiblePid = dlsym(RTLD_DEFAULT, "responsibility_get_pid_responsible_for_pid");
    host = mach_host_self();
}

uint64_t ls_ticks_to_ns(uint64_t ticks) {
    pthread_once(&once, setUp);
    // 128 bit: ticks * 125 overflows 64 bits only after centuries, but a garbage value must not wrap.
    return (uint64_t)((__uint128_t)ticks * timebase.numer / timebase.denom);
}
uint64_t ls_now(void) { return ls_ticks_to_ns(mach_absolute_time()); }
uint64_t ls_now_with_sleep(void) { return ls_ticks_to_ns(mach_continuous_time()); }

// MARK: processes

int ls_process_capacity(void) { return proc_listpids(PROC_ALL_PIDS, 0, NULL, 0) / (int)sizeof(int) + 256; }

static uint64_t coalitionOf(int pid) {
    // PROC_PIDCOALITIONINFO is not in the SDK header. The first id is the resource coalition.
    struct { uint64_t id[2], reserved[3]; } info = {0};
    return proc_pidinfo(pid, 20, 0, &info, sizeof info) >= (int)sizeof info.id ? info.id[0] : 0;
}

int ls_processes(ls_proc *out, int capacity) {
    int *pids = malloc((size_t)capacity * sizeof(int));
    if (!pids) return 0;
    int found = proc_listpids(PROC_ALL_PIDS, 0, pids, capacity * (int)sizeof(int)) / (int)sizeof(int), n = 0;
    char path[PROC_PIDPATHINFO_MAXSIZE];
    for (int i = 0; i < found; i++) {
        ls_proc p = {.pid = pids[i], .coalition = coalitionOf(pids[i])};
        // Exited but not yet reaped: nobody to name, and its usage is already in the counters of its coalition.
        if (pids[i] && !p.coalition && proc_pidpath(pids[i], path, sizeof path) <= 0) continue;
        struct rusage_info_v6 r;
        if (proc_pid_rusage(pids[i], RUSAGE_INFO_V6, (rusage_info_t *)&r) == 0) {
            p.readable = true;
            p.start = r.ri_proc_start_abstime;
            uint64_t uuid[2];
            memcpy(uuid, r.ri_uuid, sizeof uuid);
            p.image = uuid[0] ^ uuid[1];
            p.cpu = ls_ticks_to_ns(r.ri_user_time + r.ri_system_time);
            p.footprint = r.ri_phys_footprint;
            p.diskRead = r.ri_diskio_bytesread;
            p.diskWritten = r.ri_diskio_byteswritten;
            p.energy = r.ri_energy_nj;
        } else if (errno == ESRCH) {
            continue;
        }
        out[n++] = p;
    }
    free(pids);
    return n;
}

bool ls_coalition_available(void) { pthread_once(&once, setUp); return coalitionUsage != NULL; }

bool ls_coalition_usage(uint64_t coalition, ls_coalition *out) {
    // Generous buffer: the kernel copies out as much of its struct as fits, and the struct grows.
    uint64_t f[128] = {0};
    if (!ls_coalition_available() || coalitionUsage(coalition, f, sizeof f) != 0) return false;
    // Offsets measured on macOS 27 against proc_pid_rusage; the caller cross-checks them on every sample.
    *out = (ls_coalition){.exited = f[1], .cpu = ls_ticks_to_ns(f[3]), .diskRead = f[6], .diskWritten = f[7], .footprint = f[40],
                          .cpuEnergy = f[11], .neuralEnergy = f[39], .gpuEnergy = f[41]};
    return true;
}

int32_t ls_responsible_pid(int32_t pid) {
    pthread_once(&once, setUp);
    int r = responsiblePid ? responsiblePid(pid) : 0;
    return r > 0 ? r : 0;
}

bool ls_path(int32_t pid, char *out, int capacity) {
    int n = proc_pidpath(pid, out, (uint32_t)capacity);
    if (n <= 0) { out[0] = 0; return false; }
    return true;
}

bool ls_command(int32_t pid, char *out, int capacity) {
    out[0] = 0;
    if (proc_name(pid, out, (uint32_t)capacity) > 0 && out[0]) return true;
    // proc_name is refused for other users' processes, the short BSD info is not.
    struct proc_bsdshortinfo s;
    if (proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &s, sizeof s) != sizeof s) return false;
    strlcpy(out, s.pbsi_comm, (size_t)capacity);
    return out[0] != 0;
}

// MARK: totals

bool ls_cpu_ticks(uint64_t *busy, uint64_t *idle) {
    pthread_once(&once, setUp);
    natural_t cpus = 0;
    processor_info_array_t info = NULL;
    mach_msg_type_number_t count = 0;
    *busy = *idle = 0;
    if (host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cpus, &info, &count) != KERN_SUCCESS) return false;
    for (natural_t i = 0; i < cpus; i++) {
        const unsigned *t = (const unsigned *)info + i * CPU_STATE_MAX;
        *busy += (uint64_t)t[CPU_STATE_USER] + t[CPU_STATE_SYSTEM] + t[CPU_STATE_NICE];
        *idle += t[CPU_STATE_IDLE];
    }
    vm_deallocate(mach_task_self(), (vm_address_t)info, count * sizeof(integer_t));
    return cpus > 0;
}

static int64_t number(CFDictionaryRef d, CFStringRef key) {
    CFTypeRef n = d ? CFDictionaryGetValue(d, key) : NULL;
    int64_t v = 0;
    if (n && CFGetTypeID(n) == CFNumberGetTypeID()) CFNumberGetValue(n, kCFNumberSInt64Type, &v);
    return v;
}

static CFTypeRef copyProperty(io_object_t o, CFStringRef key, CFTypeID type) {
    CFTypeRef v = IORegistryEntryCreateCFProperty(o, key, NULL, 0);
    if (v && CFGetTypeID(v) != type) { CFRelease(v); return NULL; }
    return v;
}

int ls_gpu(int *percent, ls_gpu_client *out, int capacity) {
    io_iterator_t accelerators;
    io_object_t gpu;
    int n = 0;
    *percent = -1;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &accelerators)) return 0;
    while ((gpu = IOIteratorNext(accelerators))) {
        CFDictionaryRef stats = copyProperty(gpu, CFSTR("PerformanceStatistics"), CFDictionaryGetTypeID());
        if (stats) {
            if (CFDictionaryContainsKey(stats, CFSTR("Device Utilization %"))) {
                int p = (int)number(stats, CFSTR("Device Utilization %"));
                if (p > *percent) *percent = p;
            }
            CFRelease(stats);
        }
        io_iterator_t clients;
        io_object_t client;
        if (IORegistryEntryGetChildIterator(gpu, kIOServicePlane, &clients) == KERN_SUCCESS) {
            while ((client = IOIteratorNext(clients))) {
                CFStringRef creator = copyProperty(client, CFSTR("IOUserClientCreator"), CFStringGetTypeID());
                CFArrayRef usage = creator ? copyProperty(client, CFSTR("AppUsage"), CFArrayGetTypeID()) : NULL;
                char text[128];
                int pid;
                if (usage && n < capacity && CFStringGetCString(creator, text, sizeof text, kCFStringEncodingUTF8)
                    && sscanf(text, "pid %d", &pid) == 1) {
                    ls_gpu_client c = {.pid = pid};
                    IORegistryEntryGetRegistryEntryID(client, &c.entry);
                    for (CFIndex i = 0; i < CFArrayGetCount(usage); i++) {
                        CFTypeRef d = CFArrayGetValueAtIndex(usage, i);
                        if (CFGetTypeID(d) == CFDictionaryGetTypeID()) c.gpu += (uint64_t)number(d, CFSTR("accumulatedGPUTime"));
                    }
                    out[n++] = c;
                }
                if (creator) CFRelease(creator);
                if (usage) CFRelease(usage);
                IOObjectRelease(client);
            }
            IOObjectRelease(clients);
        }
        IOObjectRelease(gpu);
    }
    IOObjectRelease(accelerators);
    return n;
}

static bool isDiskImage(io_object_t driver) {
    // Bytes of a mounted image are counted again on the disk that holds the image file.
    CFTypeRef p = IORegistryEntrySearchCFProperty(driver, kIOServicePlane, CFSTR("Protocol Characteristics"), NULL,
                                                  kIORegistryIterateRecursively | kIORegistryIterateParents);
    bool image = false;
    if (p && CFGetTypeID(p) == CFDictionaryGetTypeID()) {
        CFTypeRef kind = CFDictionaryGetValue(p, CFSTR("Physical Interconnect"));
        image = kind && CFEqual(kind, CFSTR("Virtual Interface"));
    }
    if (p) CFRelease(p);
    return image;
}

int ls_disk(ls_drive *out, int capacity) {
    io_iterator_t drivers;
    io_object_t driver;
    int n = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &drivers)) return 0;
    while ((driver = IOIteratorNext(drivers))) {
        CFDictionaryRef stats = isDiskImage(driver) ? NULL : copyProperty(driver, CFSTR("Statistics"), CFDictionaryGetTypeID());
        if (stats) {
            ls_drive d = {.read = (uint64_t)number(stats, CFSTR("Bytes (Read)")), .written = (uint64_t)number(stats, CFSTR("Bytes (Write)"))};
            IORegistryEntryGetRegistryEntryID(driver, &d.entry);
            if (n < capacity) out[n++] = d;
            CFRelease(stats);
        }
        IOObjectRelease(driver);
    }
    IOObjectRelease(drivers);
    return n;
}

int ls_interfaces(ls_interface *out, int capacity) {
    int mib[6] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t length = 0;
    if (sysctl(mib, 6, NULL, &length, NULL, 0) || !length) return 0;
    length += 4096; // an interface may appear between the two calls
    char *buffer = malloc(length);
    int n = 0;
    if (buffer && !sysctl(mib, 6, buffer, &length, NULL, 0)) {
        for (char *p = buffer; p + sizeof(struct if_msghdr) <= buffer + length;) {
            struct if_msghdr *h = (void *)p;
            if (!h->ifm_msglen) break;
            if (h->ifm_type == RTM_IFINFO2 && (h->ifm_addrs & RTA_IFP) && n < capacity) {
                struct if_msghdr2 *m = (void *)p;
                struct sockaddr_dl *link = (void *)(m + 1);
                ls_interface i = {.received = m->ifm_data.ifi_ibytes, .sent = m->ifm_data.ifi_obytes};
                size_t len = link->sdl_nlen < sizeof i.name ? link->sdl_nlen : sizeof i.name - 1;
                memcpy(i.name, link->sdl_data, len);
                bool ethernet = !strncmp(i.name, "en", 2) && i.name[2] >= '0' && i.name[2] <= '9';
                // AirDrop and Sidecar use awdl/llw, which en0 does not count.
                bool peer = !strncmp(i.name, "awdl", 4) || !strncmp(i.name, "llw", 3);
                if (ethernet || peer || !strncmp(i.name, "pdp_ip", 6)) out[n++] = i;
            }
            p += h->ifm_msglen;
        }
    }
    free(buffer);
    return n;
}

static int intSysctl(const char *name, int fallback) {
    int v = 0;
    size_t size = sizeof v;
    return sysctlbyname(name, &v, &size, NULL, 0) ? fallback : v;
}

bool ls_memory_usage(ls_memory *out) {
    pthread_once(&once, setUp);
    vm_statistics64_data_t vm;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &count) != KERN_SUCCESS) return false;
    // The same sum Activity Monitor shows as "Memory Used": app memory, wired and compressed.
    uint64_t app = vm.internal_page_count > vm.purgeable_count ? vm.internal_page_count - vm.purgeable_count : 0;
    out->used = (app + vm.wire_count + vm.compressor_page_count) * (uint64_t)vm_kernel_page_size;
    uint64_t physical = 0;
    size_t size = sizeof physical;
    sysctlbyname("hw.memsize", &physical, &size, NULL, 0);
    out->physical = physical;
    out->freePercent = intSysctl("kern.memorystatus_level", -1);
    out->pressure = intSysctl("kern.memorystatus_vm_pressure_level", 0);
    return true;
}

// MARK: child processes, used by the fallbacks only

int ls_spawn(char *const argv[], int32_t *pid, int *fd) {
    int ends[2];
    if (pipe(ends)) return errno;
    fcntl(ends[0], F_SETFD, FD_CLOEXEC);
    fcntl(ends[1], F_SETFD, FD_CLOEXEC);
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attributes;
    posix_spawn_file_actions_init(&actions);
    posix_spawnattr_init(&attributes);
    posix_spawnattr_setflags(&attributes, POSIX_SPAWN_CLOEXEC_DEFAULT);
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_adddup2(&actions, ends[1], 1);
    posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0);
    char *environment[] = {"LC_ALL=C", "PATH=/usr/bin:/bin:/usr/sbin:/sbin", NULL};
    int error = posix_spawn(pid, argv[0], &actions, &attributes, argv, environment);
    posix_spawn_file_actions_destroy(&actions);
    posix_spawnattr_destroy(&attributes);
    close(ends[1]);
    if (error) { close(ends[0]); return error; }
    *fd = ends[0];
    return 0;
}

// The call behind Activity Monitor's "Not Responding". It has no public header.
typedef struct { uint32_t high, low; } psn;
static int (*hangConnection)(void);
static int (*hangStatus)(int, const psn *, double *, uint32_t *);
static bool (*hangFlag)(int, const psn *);
static int32_t (*psnOfPid)(int32_t, psn *);
static pthread_once_t hangOnce = PTHREAD_ONCE_INIT;

static void setUpHang(void) {
    void *cg = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY);
    void *as = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY);
    if (!cg || !as) return;
    hangConnection = dlsym(cg, "CGSMainConnectionID");
    hangStatus = dlsym(cg, "CGSEventAppUnresponsiveStatus");
    hangFlag = dlsym(cg, "CGSEventIsAppUnresponsive");
    psnOfPid = dlsym(as, "GetProcessForPID");
}

ls_hang ls_app_hang(int32_t pid, double *seconds) {
    pthread_once(&hangOnce, setUpHang);
    *seconds = 0;
    psn p = {0};
    if (!hangConnection || !psnOfPid || !(hangStatus || hangFlag) || psnOfPid(pid, &p)) return LS_HANG_UNKNOWN;
    int c = hangConnection();
    if (!c) return LS_HANG_UNKNOWN;
    if (!hangStatus) return hangFlag(c, &p) ? LS_HANG_NOT_RESPONDING : LS_HANG_NO;
    uint32_t flags = 0;
    double waited = 0;
    if (hangStatus(c, &p, &waited, &flags)) return LS_HANG_UNKNOWN;
    // Bit 1: not responding. Bit 2: the stage before it. Without either, the time means nothing.
    if (!(flags & 6)) return LS_HANG_NO;
    *seconds = waited;
    return flags & 2 ? LS_HANG_NOT_RESPONDING : LS_HANG_WAITING;
}

// The SMC answers fixed 80-byte messages. The layout is undocumented but has been stable for years.
typedef struct {
    uint32_t key;
    uint8_t version[8], limits[16];
    uint32_t size, type;
    uint8_t attributes, pad[3], result, status, command, pad2;
    uint32_t data32;
    uint8_t bytes[32];
} smc_call;
_Static_assert(sizeof(smc_call) == 80 && offsetof(smc_call, size) == 28 && offsetof(smc_call, result) == 40, "SMC ABI");

uint32_t ls_power_open(void) {
    io_connect_t c = 0;
    io_service_t s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!s) return 0;
    if (IOServiceOpen(s, mach_task_self(), 0, &c) != KERN_SUCCESS) c = 0;
    IOObjectRelease(s);
    return c;
}

void ls_power_close(uint32_t connection) {
    if (connection) IOServiceClose(connection);
}

static bool smcCall(io_connect_t c, const smc_call *in, smc_call *out) {
    size_t n = sizeof *out;
    return IOConnectCallStructMethod(c, 2, in, sizeof *in, out, &n) == KERN_SUCCESS && out->result == 0;
}

double ls_system_watts(uint32_t c) {
    enum { readBytes = 5, readKeyInfo = 9 };
    smc_call in = {.key = 'PSTR', .command = readKeyInfo}, out = {0};
    if (!c || !smcCall(c, &in, &out) || out.size != 4 || out.type != 'flt ') return -1;
    in = (smc_call){.key = 'PSTR', .size = 4, .command = readBytes};
    memset(&out, 0, sizeof out);
    if (!smcCall(c, &in, &out)) return -1;
    float w;
    memcpy(&w, out.bytes, sizeof w);
    return isfinite(w) && w > 0.1f && w < 2000 ? w : -1;
}
