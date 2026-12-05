#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <stdint.h>
#include <unistd.h>
#include <mach/mach.h>
#include <libproc.h>

#define CS_OPS_STATUS           0
#define CS_GET_TASK_ALLOW       0x00000004u
#define CS_RUNTIME              0x00010000u
#define CS_PLATFORM_BINARY      0x04000000u
#define CSR_ALLOW_TASK_FOR_PID  (1u << 2)

typedef uint32_t csr_config_t;

extern int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);
extern int csr_check(csr_config_t mask);
extern int csr_get_active_config(csr_config_t *config);
extern int task_read_for_pid(mach_port_name_t target_tport, int pid, mach_port_name_t *t);
extern int task_inspect_for_pid(mach_port_name_t target_tport, int pid, mach_port_name_t *t);

static int color;

static const struct {
    csr_config_t bit;
    const char *name;
} kCSR[] = {
    { 1u << 0,  "UNTRUSTED_KEXTS" },
    { 1u << 1,  "UNRESTRICTED_FS" },
    { 1u << 2,  "TASK_FOR_PID" },
    { 1u << 3,  "KERNEL_DEBUGGER" },
    { 1u << 4,  "APPLE_INTERNAL" },
    { 1u << 5,  "UNRESTRICTED_DTRACE" },
    { 1u << 6,  "UNRESTRICTED_NVRAM" },
    { 1u << 7,  "DEVICE_CONFIGURATION" },
    { 1u << 8,  "ANY_RECOVERY_OS" },
    { 1u << 9,  "UNAPPROVED_KEXTS" },
    { 1u << 10, "EXECUTABLE_POLICY_OVERRIDE" },
    { 1u << 11, "UNAUTHENTICATED_ROOT" },
    { 1u << 12, "RESEARCH_GUESTS" },
};

static void print_csr_config(void)
{
    csr_config_t config = 0;
    csr_config_t seen = 0;
    size_t i;

    if (csr_get_active_config(&config) != 0) {
        printf("SIP     active config  unreadable (%s)\n", strerror(errno));
        return;
    }

    printf("SIP     active config  0x%08x ", config);
    if (config == 0) {
        printf(" nothing relaxed\n");
        return;
    }
    for (i = 0; i < sizeof(kCSR) / sizeof(kCSR[0]); i++) {
        if (config & kCSR[i].bit) {
            printf(" %s", kCSR[i].name);
            seen |= kCSR[i].bit;
        }
    }
    if (config & ~seen) {
        printf(" (unknown 0x%x)", config & ~seen);
    }
    printf("\n");
}

static void cell(const char *text, int ok, int width)
{
    if (color) {
        printf("\033[%sm%-*s\033[0m", ok ? "32" : "34", width, text);
    } else {
        printf("%-*s", width, text);
    }
}

static void try_mach(kern_return_t (*fn)(mach_port_name_t, int, mach_port_name_t *),
                     int pid, int width)
{
    mach_port_name_t port = MACH_PORT_NULL;
    kern_return_t kr = fn(mach_task_self(), pid, &port);
    char text[16];

    if (kr == KERN_SUCCESS) {
        mach_port_deallocate(mach_task_self(), port);
        cell("ok", 1, width);
        return;
    }

    snprintf(text, sizeof(text), "kr=%d", kr);
    cell(text, 0, width);
}

static void try_bsd(int (*fn)(mach_port_name_t, int, mach_port_name_t *),
                    int pid, int width)
{
    mach_port_name_t port = MACH_PORT_NULL;
    char text[16];

    if (fn(mach_task_self(), pid, &port) == 0) {
        mach_port_deallocate(mach_task_self(), port);
        cell("ok", 1, width);
        return;
    }

    if (errno == EPERM) {
        snprintf(text, sizeof(text), "EPERM");
    } else {
        snprintf(text, sizeof(text), "errno=%d", errno);
    }
    cell(text, 0, width);
}

static const char *yes(unsigned int flags, unsigned int bit)
{
    return (flags & bit) ? "yes" : "-";
}

int main(int argc, char **argv)
{
    int i;

    if (argc < 2) {
        fprintf(stderr, "usage: %s <pid> [pid ...]\n", argv[0]);
        return 2;
    }

    color = isatty(STDOUT_FILENO) || getenv("TFP_COLOR") != NULL;

    printf("caller  uid %d\n", (int)geteuid());
    print_csr_config();
    printf("SIP     CSR_ALLOW_TASK_FOR_PID  ");
    if (csr_check(CSR_ALLOW_TASK_FOR_PID) == 0) {
        printf("allowed\n\n");
    } else {
        printf("enforced (%s)\n\n", errno == EPERM ? "EPERM" : strerror(errno));
    }

    printf("%-7s %-17s %-11s %-9s %-8s %-5s %-9s %-7s %-8s %s\n",
           "pid", "process", "csflags", "platform", "runtime", "gta",
           "control", "read", "inspect", "name");

    for (i = 1; i < argc; i++) {
        int pid = atoi(argv[i]);
        char name[64] = "?";
        unsigned int flags = 0;
        char hex[16] = "?";

        if (proc_name(pid, name, sizeof(name)) <= 0) {
            char path[PROC_PIDPATHINFO_MAXSIZE];
            const char *base;

            if (proc_pidpath(pid, path, sizeof(path)) > 0) {
                base = strrchr(path, '/');
                snprintf(name, sizeof(name), "%s", base ? base + 1 : path);
            } else {
                snprintf(name, sizeof(name), "?");
            }
        }
        if (csops(pid, CS_OPS_STATUS, &flags, sizeof(flags)) == 0) {
            snprintf(hex, sizeof(hex), "0x%08x", flags);
        }

        printf("%-7d %-17.17s %-11s %-9s %-8s %-5s ",
               pid, name, hex,
               yes(flags, CS_PLATFORM_BINARY), yes(flags, CS_RUNTIME),
               yes(flags, CS_GET_TASK_ALLOW));
        try_mach(task_for_pid, pid, 9);
        try_bsd(task_read_for_pid, pid, 7);
        try_bsd(task_inspect_for_pid, pid, 8);
        try_mach(task_name_for_pid, pid, 0);
        printf("\n");
    }

    return 0;
}
