# SIP and `task_for_pid`: research notes and reusable checks

Started 2026-12-04, on macOS 26.7.3 (25G342), Darwin 25.6.0, arm64.

## The question

The timeline slide's notes said "SIP was about `task_for_pid` from day one",
because the first `csr.h` already has a switch called `CSR_ALLOW_TASK_FOR_PID`.
The SIP slide says the opposite: with SIP off, `task_for_pid` behaved the same
on all three targets. Its thesis is that SIP is not the gate.

Reading the source cannot settle this (see below). So it is settled by an
experiment that anyone can run from this repo.

## What the open source says

| check | result |
|---|---|
| `bsd/sys/csr.h` exists | from **xnu-2782** (10.10 Yosemite), absent in xnu-1228 |
| `CSR_ALLOW_TASK_FOR_PID` | bit 2 (`1 << 2`), present in the very first `csr.h` |
| SIP default, `bsd/kern/kern_csr.c` | xnu-2782: `csr_allow_all = 1`, off unless booted with `rootless=1`. xnu-3247 (10.11 El Capitan): `csr_allow_all = 0`, on by default |
| who checks `CSR_ALLOW_TASK_FOR_PID`, xnu main | **only** `osfmk/kern/host.c`, in `host_set_special_port` |
| xnu-3247 task-port files (`vm_unix.c`, `ipc_tt.c`, `processor.c`, `kern_proc.c`, `host.c`) | no reference at all |

**Conclusion.** Inside open-source xnu, this switch does not touch the
`task_for_pid` path. Whatever it relaxes for `task_for_pid` lives in
closed-source code, most likely AMFI. What can be said on stage from source alone
is "SIP's first header has a switch with that name", not "SIP was built for
`task_for_pid`".

Two more facts used by the tooling:

- `csr_check` and `csr_get_active_config` are exported by
  `libsystem_kernel.dylib`, but no SDK header declares them; there is no
  `sys/csr.h` in the SDK. The prototypes come from xnu's `csr.h`:
  `typedef uint32_t csr_config_t;` `int csr_check(csr_config_t mask);`
  `int csr_get_active_config(csr_config_t *config);`
- The libsyscall wrapper returns `__csrctl(...)` as is: `0` means allowed, and
  `-1` with `errno == EPERM` means enforced.

## `csrutil` on this macOS

`csrutil` with no arguments documents only `clear`, `disable`, `enable`,
`status`, `allow-research-guests` and `authenticated-root`. **No per-switch
option is documented.** `csrutil enable --without debug`
is not listed, but Recovery on macOS 26.7.3 accepts it (2026-12-04).

In Recovery, try the narrow option first and fall back:

```sh
csrutil enable --without debug
csrutil disable
```

Whichever one is accepted, the result files record exactly which switches were
relaxed: `tfp` prints `csr_get_active_config` with each bit named. A full
`disable` is also what the original SIP-off measurements in notes.txt used, so
its numbers are directly comparable.

To restore, in Recovery:

```sh
csrutil enable
```

## The experiment

Both pieces are built by `./build.sh` like everything else.

- **`tfp <pid> [pid ...]`** prints:
  - the caller's uid,
  - the active SIP config,
  - whether `CSR_ALLOW_TASK_FOR_PID` is relaxed,
  - one row per pid: process name, csflags (platform / runtime /
    get-task-allow), and the result of all four flavors (`task_for_pid`,
    `task_read_for_pid`, `task_inspect_for_pid`, `task_name_for_pid`).

  Refusals are blue: the kernel saying no.
- **`sip_matrix.sh`**:
  - starts fresh `target`, `target-hardened` and `/bin/sleep`. `/bin/sleep` is a
    platform binary; it stands in for "Apple's process" without touching
    launchd.
  - adds launchd (pid 1) and runs `tfp` on all four.
  - records two behaviours against `target` and `target-hardened`: whether
    `DYLD_INSERT_LIBRARIES` fires the interpose hook, and whether `lldb` can
    attach.
  - saves everything to `results/sip-<on|off>-<user|root>.txt`.

  Under `sudo`, the targets still run as the invoking user, so only the caller
  changes between runs.

| run | SIP | caller | command |
|---|---|---|---|
| A | on | user | `./sip_matrix.sh` |
| B | on | root | `sudo ./sip_matrix.sh` (in a real terminal, for the password) |
| C | off | user | `./sip_matrix.sh`, after the Recovery step |
| D | off | root | `sudo ./sip_matrix.sh` |

### Results (macOS 26.7.3, 25G342)

Files: `results/sip-on-user.txt` (A), `sip-on-root.txt` (B),
`sip-off-user.txt` (C), `sip-off-root.txt` (D). C and D used a full
`csrutil disable`: active config `0x6f` = UNTRUSTED_KEXTS, UNRESTRICTED_FS,
TASK_FOR_PID, KERNEL_DEBUGGER, UNRESTRICTED_DTRACE, UNRESTRICTED_NVRAM.

`task_for_pid` (control port) from `tfp`, which carries no entitlements:

| target | A: on, user | B: on, root | C: off, user | D: off, root |
|---|---|---|---|---|
| `target` (get-task-allow) | ok | ok | ok | ok |
| `target-hardened` | refused | refused | refused | **ok** |
| `/bin/sleep` (platform) | refused | refused | refused | **ok** |
| launchd | refused | refused | refused | **ok** |

read and inspect follow the control column exactly. name: everything gets it,
except launchd for the user (A, C); root gets it in B and D.

Behaviour rows, against `target-hardened`:

| | A | B | C | D |
|---|---|---|---|---|
| `DYLD_INSERT_LIBRARIES` hook | blocked | blocked | **fired** | **fired** |
| `lldb` attach | refused | refused | **attached** | **attached** |

csflags set at exec, SIP on vs off (names from `flags.h`):

| process | SIP on | SIP off | bits gone |
|---|---|---|---|
| `target` | `0x22000205` | `0x22000005` | CS_KILL |
| `target-hardened` | `0x22011311` | `0x22010001` | CS_ENFORCEMENT, CS_KILL, CS_HARD, CS_FORCED_LV |
| `/bin/sleep` | `0x26011b11` | `0x26010801` | CS_ENFORCEMENT, CS_KILL, CS_HARD, CS_FORCED_LV |
| launchd | `0x26015b11` | `0x26014a01` | CS_ENFORCEMENT, CS_HARD, CS_FORCED_LV |

CS_RUNTIME stays set everywhere. The hardened runtime flag survives; what goes
is enforcement and library validation.

### What it means

1. **For a normal user, SIP is not the gate.** C matches A cell for cell in
   `tfp`. `CSR_ALLOW_TASK_FOR_PID` reads as allowed, and an unentitled user
   tool still cannot take a hardened or platform task port.
2. **For root, SIP is the gate.** B to D is the only column change in the
   task-port table: root goes from "name port only" to control of everything,
   launchd included. This is the effect `CSR_ALLOW_TASK_FOR_PID` has, and it is
   in closed source: xnu checks the switch only in `host_set_special_port`.
3. **SIP off also changes what AMFI writes at exec.** Library validation and
   enforcement are dropped, so the dyld hook fires on the hardened target. lldb,
   whose debugserver is Apple-signed and entitled, attaches even as the user
   (C), while `tfp` as the user is still refused. The difference is the
   debugger's entitlement, not the uid.

What the stage can say (final wording, after E and F below): "um bit,
CSR_ALLOW_TASK_FOR_PID, é o portão do root e do lldb da Apple, não o da sua
ferramenta." The exec-time loosening is a separate switch (E and F). The
timeline's "SIP was about task_for_pid from day one" is replaced by "the first
csr.h already had the bit; it is the gate for root and for Apple's lldb".

### E and F: `csrutil enable --without debug`

Files: `results/sip-custom-user.txt` (E), `sip-custom-root.txt` (F).
`csrutil status` reports `unknown (Custom Configuration)`, with only
"Debugging Restrictions: disabled". The active config is `0x00000004`: exactly
one switch, **`CSR_ALLOW_TASK_FOR_PID`**. `--without debug` relaxes that bit
and nothing else.

| | A: on, user | B: on, root | **E: debug, user** | **F: debug, root** | C: off, user | D: off, root |
|---|---|---|---|---|---|---|
| `tfp` control of target-hardened, sleep, launchd | refused | refused | refused | **ok** | refused | ok |
| csflags at exec | normal | normal | **normal** | **normal** | relaxed | relaxed |
| dyld hook on target-hardened | blocked | blocked | **blocked** | **blocked** | fired | fired |
| lldb attach to target-hardened | refused | refused | **attached** | **attached** | attached | attached |

### What one bit does

Isolating `CSR_ALLOW_TASK_FOR_PID` splits the C/D effects into two groups:

- **This bit alone** gives root every task port, launchd included (F = D).
  It also lets lldb attach to the hardened target even as the user (E = C).
  An unentitled tool running as the user is still refused (E = A). So the bit
  opens the door for root and for Apple's entitled debugger, not for an
  ordinary process.
- **Not this bit:** the exec-time csflags changes (CS_ENFORCEMENT, CS_KILL,
  CS_HARD and CS_FORCED_LV dropped) and the dyld hook firing on the hardened
  target. In E and F the csflags words match A exactly, so those come from one
  of the other five switches a full `disable` relaxes. Which one is not yet
  measured.

So the switch named in the very first `csr.h` does exactly what its name says,
and is measurable in isolation. Its effect lives outside open-source xnu.

Restore with `csrutil clear` or `csrutil enable` in Recovery.

## Reusable checks

All of these are read-only. The xnu ones need only `curl` and `git`, no GitHub
login.

### Fetching xnu at a release tag

```sh
X=https://raw.githubusercontent.com/apple-oss-distributions/xnu
xnu() { curl -fsSL "$X/$1/$2"; }
tags() { git ls-remote --tags https://github.com/apple-oss-distributions/xnu "xnu-$1*" | awk '{print $2}' | sed 's#refs/tags/##; s#\^{}##' | sort -uV; }
```

`tags 3247` lists every El Capitan tag. `xnu <tag> <path>` prints a file at that
tag. Tags used here, with the usual mapping to macOS releases. The mapping was
not checked separately.

| tag | macOS |
|---|---|
| xnu-792 | 10.4 Tiger |
| xnu-1228 | 10.5 Leopard |
| xnu-2782.1.97 | 10.10 Yosemite |
| xnu-3247.1.106 | 10.11 El Capitan |
| xnu-4570.1.46 | 10.13 High Sierra |
| xnu-4903.221.2 | 10.14 Mojave |
| xnu-6153.11.26 | 10.15 Catalina |
| xnu-7195.50.7.100.1 | 11 Big Sur |
| xnu-8019.41.5 | 12 Monterey |
| xnu-8792.41.9 | 13 Ventura |

### SIP / CSR

```sh
for t in xnu-1228 xnu-2782.1.97 xnu-3247.1.106; do
    printf '%-16s ' "$t"
    xnu "$t" bsd/sys/csr.h >/dev/null 2>&1 && echo "csr.h present" || echo "csr.h absent"
done

xnu xnu-2782.1.97 bsd/sys/csr.h | grep -E '#define CSR_ALLOW'

for t in xnu-2782.1.97 xnu-3247.1.106; do
    printf '%-16s ' "$t"
    xnu "$t" bsd/kern/kern_csr.c | grep 'static int csr_allow_all'
done

xnu xnu-2782.1.97 bsd/kern/kern_csr.c | grep -n -A6 'rootless'

xnu main osfmk/kern/host.c | grep -n -B12 -A6 'CSR_ALLOW_TASK_FOR_PID'

for f in osfmk/kern/host.c bsd/vm/vm_unix.c osfmk/kern/ipc_tt.c osfmk/kern/processor.c bsd/kern/kern_proc.c; do
    printf '%-24s %s\n' "$f" "$(xnu xnu-3247.1.106 "$f" | grep -c CSR_ALLOW_TASK_FOR_PID)"
done

xnu main libsyscall/wrappers/csr.c | sed -n '/^csr_check/,/^}/p'
```

To find every caller of a symbol on xnu's current branch, without a GitHub login:

```sh
git clone --depth 1 https://github.com/apple-oss-distributions/xnu /tmp/xnu
grep -rn CSR_ALLOW_TASK_FOR_PID /tmp/xnu --include='*.c' --include='*.h'
```

With the `gh` CLI logged in, the same search without cloning:

```sh
gh search code "CSR_ALLOW_TASK_FOR_PID" --repo apple-oss-distributions/xnu --json path --jq '.[].path'
```

### This machine

```sh
csrutil status
csrutil 2>&1 | head -30

ls "$(xcrun --show-sdk-path)/usr/include/sys/csr.h"
dyld_info -exports /usr/lib/system/libsystem_kernel.dylib | grep -E '_csr_check|_csr_get_active_config|_task_(for|read_for|inspect_for|name_for)_pid$'

/bin/sleep 30 & ./csflags $! | grep -E 'csflags|PLATFORM'; kill $!

DevToolsSecurity -status
```

### The timeline slide (notes.txt sections 22 and 23)

```sh
for t in xnu-6153.11.26 xnu-7195.50.7.100.1; do
    echo "== $t"
    xnu "$t" bsd/kern/syscalls.master | grep -E 'task_(read|inspect)_for_pid'
    xnu "$t" osfmk/mach/mach_types.h | grep -oE 'TASK_FLAVOR_(CONTROL|READ|INSPECT|NAME)' | sort -u | tr '\n' ' '; echo
done

for t in xnu-4570.1.46 xnu-4903.221.2; do
    printf '%-16s ' "$t"
    xnu "$t" osfmk/kern/cs_blobs.h | grep -E 'define[[:space:]]+CS_RUNTIME' || echo "no CS_RUNTIME"
done

xnu xnu-792 bsd/vm/vm_unix.c | awk '/^task_for_pid\(/,/^}/' | grep -n -E 'suser|cr_ruid|getuid'
xnu xnu-1228 bsd/vm/vm_unix.c | awk '/^task_for_pid\(/,/^}/' | grep -n -E 'posix_check|check_task_access|mac_proc_check_get_task'

for t in xnu-7195.50.7.100.1 xnu-8019.41.5 xnu-8792.41.9; do
    printf '%-22s %s\n' "$t" "$(xnu "$t" tests/task_for_pid_entitlement.plist | grep -oE 'com\.apple\.[a-z.-]+' | sort -u | tr '\n' ' ')"
done
xnu main bsd/kern/kern_proc.c | grep -n 'system-task-ports'

lldb -b -o 'b main' -o run -o 'dis -n task_for_pid' -o 'dis -n task_read_for_pid' -o kill -- ./csflags 1 2>&1 | grep -E 'mov|svc'
```
