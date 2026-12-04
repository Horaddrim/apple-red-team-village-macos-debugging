#ifndef PROC_FLAGS_H
#define PROC_FLAGS_H

/*
 * P_* process flags, as printed by detect_debugger() out of kinfo_proc.kp_proc.p_flag.
 *
 * These are NOT the CS_* code signing flags in flags.h - different word,
 * different owner. p_flag is BSD process state; csflags is what AMFI wrote at
 * exec(). Values and comments from the SDK header:
 *   $(xcrun --show-sdk-path)/usr/include/sys/proc.h
 */

#include "flags.h"

static const struct flag_desc kProcFlags[] = {
    { 0x00000001, "P_ADVLOCK",            "may hold a POSIX advisory lock" },
    { 0x00000002, "P_CONTROLT",           "has a controlling terminal" },
    { 0x00000004, "P_LP64",               "process is LP64" },
    { 0x00000008, "P_NOCLDSTOP",          "no SIGCHLD when children stop" },
    { 0x00000010, "P_PPWAIT",             "parent waiting for child exec/exit" },
    { 0x00000020, "P_PROFIL",             "has started profiling" },
    { 0x00000040, "P_SELECT",             "selecting; wakeup/waiting danger" },
    { 0x00000080, "P_CONTINUED",          "was stopped and continued" },
    { 0x00000100, "P_SUGID",              "set privileges since last exec" },
    { 0x00000200, "P_SYSTEM",             "sys proc: no sigs, stats or swap" },
    { 0x00000400, "P_TIMEOUT",            "timing out during sleep" },
    { 0x00000800, "P_TRACED",             "debugged process being traced" },
    { 0x00001000, "P_DISABLE_ASLR",       "ASLR disabled for this process" },
    { 0x00002000, "P_WEXIT",              "working on exiting" },
    { 0x00004000, "P_EXEC",               "process called exec" },
    { 0x00008000, "P_OWEUPC",             "owes an addupc() call at next ast" },
    { 0x00010000, "P_AFFINITY",           "xnu documents this one only as xxx" },
    { 0x00020000, "P_TRANSLATED",         "xnu documents this one only as xxx" },
    { 0x00040000, "P_DELAYIDLESLEEP",     "delays idle sleep on disk IO" },
    { 0x00080000, "P_CHECKOPENEVT",       "checks vnode OPENEVT flag on open" },
    { 0x00100000, "P_DEPENDENCY_CAPABLE", "may call vfs_markdependency()" },
    { 0x00200000, "P_REBOOT",             "process called reboot()" },
    { 0x00400000, "P_RESV6",              "used to be P_TBE" },
    { 0x00800000, "P_RESV7",              "used to be P_SIGEXC" },
    { 0x01000000, "P_THCWD",              "process has thread cwd" },
    { 0x02000000, "P_RESV9",              "used to be P_VFORK" },
    { 0x04000000, "P_ADOPTPERSONA",       "process adopted a persona" },
    { 0x08000000, "P_RESV11",             "used to be P_INVFORK" },
    { 0x10000000, "P_NOSHLIB",            "no shared libs are in use" },
    { 0x20000000, "P_FORCEQUOTA",         "force quota for root" },
    { 0x40000000, "P_NOCLDWAIT",          "no zombies when child procs exit" },
    { 0x80000000, "P_NOREMOTEHANG",       "do not hang on remote FS ops" },
};

#endif /* PROC_FLAGS_H */
