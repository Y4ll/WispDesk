// WispDesk memory probe: does the desktop, the browser and a Windows program fit in the app at once?
//
// eboot.bin carries an image the size of WinePS4's desktop (88 MiB) and starts ui.bin, net.bin, web.bin
// (OrbisWeb's processes: 108, 99, 122 MiB, its docs' v00.05 figures) and win.bin (100 MiB, a Windows
// program) as local processes. It is built once for each flexible pool size asked for (FLEX_MIB).
// Results: a PS4 notification and /data/WispDesk/memprobe.log.
#include <cerrno>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstring>

#include <poll.h>
#include <ps4_kit.h>
#include <ps4_kit_diag.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

extern "C" {
int sceSystemServiceAddLocalProcess(int app_id, const char *path, const char *const *argv, const void *param);
int sceSystemServiceKillLocalProcess(int app_id, int local_id);
int sceSystemServiceGetAppIdOfBigApp(void);
int sceSystemServiceGetParentSocket(void);
int sceKernelAvailableFlexibleMemorySize(size_t *size);
int sceKernelSendNotificationRequest(int device, void *request, size_t size, int blocking);

PS4_DIAG_DATA_DIR("/data/WispDesk/kit");

void ps4_kit_configure_heap(ps4_kit_heap_options *options)
{
    options->log_tag = "probe";
    options->source_order = PS4_KIT_HEAP_DIRECT_FIRST;
    options->direct_max = static_cast<size_t>(32) << 20;
}
}

#if defined(FLEX_MIB) && FLEX_MIB > 0
// The parent asks the kernel for a bigger flexible pool (SceKernelMemParam, as OrbisWeb's ui/main.cpp).
// It must not be const: it has to replace ps4-kit's weak all-null one (runtime/ps4_crt1.S).
extern "C" {
uint64_t probe_flexible_size = static_cast<uint64_t>(FLEX_MIB) << 20;
struct ProbeMemParam {
    uint64_t size;
    void *extended_page_table;
    uint64_t *flexible_memory_size;
    void *extended_memory_1;
    void *extended_gpu_page_table;
    void *extended_memory_2;
};
__attribute__((used, section(".data.rel.ro._sceKernelMemParam"))) ProbeMemParam _sceKernelMemParam = {
    sizeof(ProbeMemParam), nullptr, &probe_flexible_size, nullptr, nullptr, nullptr };
}
#define ASKED_MIB FLEX_MIB
#else
#define ASKED_MIB 448
#endif

static int flexible_mib()
{
    size_t size = 0;
    return sceKernelAvailableFlexibleMemorySize(&size) ? -1 : static_cast<int>(size >> 20);
}

#ifndef PARENT
// in .bss: part of the process's image, without making the package bigger
static char ballast[static_cast<size_t>(BALLAST_MIB) << 20];

int main(int, char **)
{
    ps4_kit_set_exit_ends_process_only(1);
    volatile char *p = ballast;
    for (size_t i = 0; i < sizeof ballast; i += 16384)
        p[i] = 1;
    const int fd = sceSystemServiceGetParentSocket();
    const int free_mib = flexible_mib();
    if (fd >= 0 && write(fd, &free_mib, sizeof free_mib) == sizeof free_mib) {
        char c;
        while (read(fd, &c, 1) < 0 && errno == EINTR) { }  // until the parent closes
    }
    _exit(0);
}
#else
// the size of WinePS4's desktop (its NOTES.md: 86 + 2 MiB of the pool)
static char desktop_ballast[static_cast<size_t>(88) << 20];

static FILE *log_file;

static void say(const char *fmt, ...) __attribute__((format(printf, 1, 2)));
static void say(const char *fmt, ...)
{
    if (!log_file)
        return;
    va_list args;
    va_start(args, fmt);
    std::vfprintf(log_file, fmt, args);
    va_end(args);
    std::fputc('\n', log_file);
    std::fflush(log_file);
    fsync(fileno(log_file));
}

static void notify(const char *text)
{
    struct {
        char unused[45];
        char message[3075];
    } request = {};
    std::snprintf(request.message, sizeof request.message, "%s", text);
    sceKernelSendNotificationRequest(0, &request, sizeof request, 0);
}

int main(int, char **)
{
    volatile char *d = desktop_ballast;
    for (size_t i = 0; i < sizeof desktop_ballast; i += 16384)
        d[i] = 1;
    mkdir("/data/WispDesk", 0777);
    log_file = std::fopen("/data/WispDesk/memprobe.log", "a");
    const int app_id = sceSystemServiceGetAppIdOfBigApp();
    say("==== memory probe, asked for %d MiB: app id 0x%x, %d MiB flexible free at start (desktop loaded)",
        ASKED_MIB, app_id, flexible_mib());

    static const char *const names[4] = { "ui", "net", "web", "win" };
    int ids[4] = { -1, -1, -1, -1 }, sockets[4] = { -1, -1, -1, -1 };
    int started = 0;
    for (int i = 0; i < 4 && app_id >= 0; i++) {
        int sv[2];
        if (socketpair(AF_UNIX, SOCK_STREAM, 0, sv)) {
            say("%s: socketpair failed (errno %d)", names[i], errno);
            break;
        }
        char path[32];
        std::snprintf(path, sizeof path, "/app0/%s.bin", names[i]);
        static const char *const argv[] = { "--memprobe", nullptr };
        uint32_t param[0x8c / 4] = {};
        param[0] = sizeof param;
        param[1] = static_cast<uint32_t>(sv[1]);
        param[2] = 1;
        ids[i] = sceSystemServiceAddLocalProcess(app_id, path, argv, param);
        if (ids[i] < 0) {
            say("%s: NOT started (0x%08x), %d MiB flexible free", names[i], static_cast<unsigned>(ids[i]), flexible_mib());
            close(sv[0]);
            close(sv[1]);
            break;
        }
        // (our copy of the child's end stays open until it answers, as OrbisWeb does)
        pollfd pfd = { sv[0], POLLIN, 0 };
        int child_free = -1;
        const bool answered = poll(&pfd, 1, 20000) == 1 && read(sv[0], &child_free, sizeof child_free) == sizeof child_free;
        close(sv[1]);
        sockets[i] = sv[0];
        if (!answered) {
            say("%s: started (local %d) but did not answer", names[i], ids[i]);
            break;
        }
        started++;
        say("%s: started; it sees %d MiB free, the parent %d MiB", names[i], child_free, flexible_mib());
    }

    char result[160];
    std::snprintf(result, sizeof result, "WispDesk %d: %d de 4 procesos arrancados. Memoria flexible libre: %d MiB",
        ASKED_MIB, started, flexible_mib());
    say("%s", result);
    notify(result);
    sleep(5);
    for (int i = 0; i < 4; i++) {
        if (sockets[i] >= 0)
            close(sockets[i]);
    }
    sleep(1);
    for (int i = 0; i < 4; i++)
        if (ids[i] >= 0)
            sceSystemServiceKillLocalProcess(app_id, ids[i]);
    if (log_file)
        std::fclose(log_file);
    return 0;
}
#endif
