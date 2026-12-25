#pragma once
#include <stdbool.h>
#include <stdint.h>

/// One process as the kernel reports it. Times are nanoseconds, already converted from mach ticks.
typedef struct {
    int32_t pid;
    bool readable;          // false: another user's process; only pid and coalition are valid
    uint64_t coalition;     // 0 when unknown
    uint64_t start;         // mach_absolute_time of the launch; tells a reused pid apart
    uint64_t image;         // derived from the executable's UUID; changes when a shell execs a tool
    uint64_t cpu, footprint, diskRead, diskWritten;
    uint64_t energy;        // nanojoules, CPU only
} ls_proc;

/// Counters of a resource coalition. They include members that already exited or belong to root.
typedef struct {
    uint64_t exited, cpu, diskRead, diskWritten, footprint;
    uint64_t cpuEnergy, gpuEnergy, neuralEnergy; // nanojoules; the GPU's are booked every 500 ms
} ls_coalition;

typedef struct {
    uint64_t entry;         // registry id of the GPU user client, never reused
    int32_t pid;
    uint64_t gpu;           // nanoseconds
} ls_gpu_client;

typedef struct {
    uint64_t entry;         // registry id of the drive, never reused
    uint64_t read, written; // bytes since it was connected
} ls_drive;

typedef struct {
    char name[16];
    uint64_t received, sent;
} ls_interface;

typedef struct {
    uint64_t used, physical;
    int32_t freePercent;    // -1 when unknown
    int32_t pressure;       // 1 normal, 2 warning, 4 critical, 0 unknown
} ls_memory;

uint64_t ls_now(void);                  // nanoseconds, stops during sleep
uint64_t ls_now_with_sleep(void);       // nanoseconds, keeps running during sleep
uint64_t ls_ticks_to_ns(uint64_t ticks);

/// Upper bound for the buffer of ls_processes, with room for processes started meanwhile.
int ls_process_capacity(void);
int ls_processes(ls_proc *out, int capacity);
bool ls_coalition_available(void);
bool ls_coalition_usage(uint64_t coalition, ls_coalition *out);
/// The pid macOS holds responsible for another one, or 0.
int32_t ls_responsible_pid(int32_t pid);
bool ls_path(int32_t pid, char *out, int capacity);
bool ls_command(int32_t pid, char *out, int capacity);

bool ls_cpu_ticks(uint64_t *busy, uint64_t *idle);
/// Returns the number of clients written. percent is -1 when the driver does not report it.
int ls_gpu(int *percent, ls_gpu_client *out, int capacity);
/// Physical drives only. Returns the number written.
int ls_disk(ls_drive *out, int capacity);
/// Physical interfaces only: no loopback, tunnels, bridges or virtual machine networks.
int ls_interfaces(ls_interface *out, int capacity);
bool ls_memory_usage(ls_memory *out);

/// Opens the SMC, 0 when there is none. Release with IOServiceClose.
uint32_t ls_power_open(void);
void ls_power_close(uint32_t connection);
/// Watts the whole Mac draws, renewed by the SMC once a second. Negative when unavailable.
double ls_system_watts(uint32_t connection);

typedef enum { LS_HANG_UNKNOWN = -1, LS_HANG_NO = 0, LS_HANG_WAITING = 1, LS_HANG_NOT_RESPONDING = 2 } ls_hang;
/// Whether an app answers its events. seconds: since the first unanswered one, else 0.
ls_hang ls_app_hang(int32_t pid, double *seconds);

/// Runs an absolute path with stdout on a pipe and nothing else inherited. Returns 0 or an errno.
int ls_spawn(char *const argv[], int32_t *pid, int *fd);
