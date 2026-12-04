---
theme: default
title: Debugging macOS
info: |
  ## Debugging macOS — a deep dive
  Mach task ports, entitlements, and what the debugger is really doing.
colorSchema: dark
fonts:
  sans: 'Monaco'
  serif: 'Monaco'
  mono: 'Monaco'
  provider: none
themeConfig:
  primary: '#00ff41'
lineNumbers: false
transition: fade
duration: 45min
drawings:
  persist: false
layout: center
class: text-center
---

# Debugging macOS

<div class="mt-14 text-sm tracking-wide op-70">
  Igor Franca<span class="blink">_</span>
</div>

<style>
.blink {
  animation: blink 1.1s steps(1) infinite;
}
@keyframes blink {
  50% { opacity: 0; }
}
</style>

---
layout: two-cols
layoutClass: gap-12
---

# whoami

<v-clicks>

- AppSec Specialist & Tech Lead @ `insert_big_bank_here`
- Focado em SigInt e segurança mobile
- Engenharia de Compiladores, Engenharia Reversa, Game Hacking e Velejar

</v-clicks>

::right::

# motivações

<v-clicks>

- Cansei de ouvir pessoas com medo de debuggers
- Ecosistema Apple tem seus quirks, sim
- Porque eu acredito lol

</v-clicks>

---
layout: center
class: text-center
---

# ta, primeiro, que p***a é um debugger mesmo?

<!--
Beat de respiro. Só a pergunta, sem nada em volta.

The whole talk is the answer to this, and the point of leaving it alone on a
slide is to let the audience notice they cannot actually answer it. Everyone has
used a debugger; almost nobody can say what it does mechanically.

Ask it out loud, wait, then advance. The next slide is the embarrassingly simple
version of the answer.
-->

---
clicks: 4
---

# no fundo, o plano é esse

<div class="text-sm op-60 -mt-3 mb-6">dois processos — e quatro passos quase ofensivos de tão simples</div>

<div class="plan">

<div class="pbox blue">
  <div class="pname">debugger</div>
  <div class="pwho">o nosso processo &nbsp;·&nbsp; <code>hddb</code></div>
</div>

<div class="pmid">
  <div class="plabel">task port</div>
  <div class="pshaft">&#9472;&#9472;&#9472;&#9472;&#9472;&#9472;&#9654;</div>
  <div class="plabel dim">read &nbsp;·&nbsp; write &nbsp;·&nbsp; brk</div>
</div>

<div class="pbox grey">
  <div class="pname">target</div>
  <div class="pwho">o alvo &nbsp;·&nbsp; não colabora em nada</div>
</div>

</div>

<v-clicks>

- pegar um **task port**
- criar um jeito de **ler e escrever** na memória do processo remoto
- colocar **breakpoints**
- **profit??**

</v-clicks>

<style>
.plan {
  display: grid;
  grid-template-columns: 1fr 1.15fr 1fr;
  align-items: center;
  gap: 0.6rem;
  margin-bottom: 1.6rem;
}
.pbox {
  text-align: center;
  padding: 0.85em 0.6em;
  border: 1px solid;
  border-radius: 2px;
}
.pbox.blue {
  border-color: #3b82f6;
  background: rgba(59, 130, 246, 0.1);
  color: #b9d2ff;
}
.pbox.grey {
  border-color: #6b7280;
  background: rgba(107, 114, 128, 0.1);
  color: #c9ccd1;
}
.pname {
  font-size: 0.95rem;
}
.pwho {
  font-size: 0.6rem;
  opacity: 0.6;
  margin-top: 0.35em;
}
.pwho code {
  padding: 0;
  border: none;
  background: none;
  color: inherit;
  font-size: inherit;
}
.pmid {
  text-align: center;
}
.plabel {
  font-size: 0.6rem;
  opacity: 0.7;
}
.plabel.dim {
  opacity: 0.45;
}
.pshaft {
  color: #00ff41;
  font-size: 0.85rem;
  line-height: 1.5;
  letter-spacing: -1px;
}
.slidev-layout ul > li {
  font-size: 0.95rem;
  margin: 0.5em 0;
}
</style>

<!--
A transicao. Slide de um minuto, sem demo.

The diagram is deliberately stupid: two boxes. Blue is us, grey is the target,
and grey is grey for the same reason it is grey on the map and the mechanism
slide that follow — the target never runs on our behalf. It does not cooperate, it does not
consent, it does not even know. Everything happens in our context or the
kernel's.

The arrow is the whole talk in one line: first you need a task port, and only
then do read, write and brk become possible. Nothing above the arrow works
without it. That is why the next two thirds of the talk are about one trap.

The four bullets are the roadmap — point back at this slide later:
  1. task port          -> task_for_pid, the entitlement fight
  2. ler/escrever       -> mach_vm_read / mach_vm_write
  3. breakpoints        -> brk #0 + a Mach exception port, no ptrace
  4. profit??           -> the joke

"profit??" is Aleph One, "Smashing the Stack for Fun and Profit", Phrack 49-14,
1996. If the room is young, say the name out loud — it is the article that
taught most of us this stuff, and the wink is worth the two seconds.

And the honest version of the joke: by the end, items 1 to 3 are all done with
hddb.c, 514 lines of C. There is no step 4. That IS step 4.
-->

---
clicks: 5
---

# o mapa

<div class="text-sm op-60 -mt-3 mb-2">quem mais pega um task port — e quem deixa</div>

<div class="mx-auto" style="width: 86%">
<DebugMap :step="$clicks" />
</div>

<div v-click="5" class="text-sm">
  <span class="op-60">todo caminho pelo kernel bate na mesma caixa — </span><span class="text-[#00ff41]">o resto da talk é abrir ela</span>
</div>

<!--
The map of the whole talk, as a skeleton. The box in the middle is a question
mark on purpose: the recap shows this same map with the box filled in.

Four ways to get at another process, one per click:
  1. lldb (amber) - debugserver: ptrace plus a task port.
  2. vmmap (grey) - Apple's own tool. Only a task port, and a wall of
     entitlements. It comes back on "mas o que bloqueou a gente?".
  3. hddb (green) - ours. A task port plus an exception port. No ptrace.
  4. DYLD_INTERPOSE (dashed) - not a debugger at all. dyld swaps a symbol
     before main() and never asks the kernel's gate.

Click 5: every path through the kernel hits the same box. Do not say what is
in it yet.

Frida is not on the map because its path was never measured for this talk. If
asked, say exactly that.
-->

---
clicks: 4
---

# por dentro: três jeitos de entrar em outro processo

<div class="relative w-full" style="height: 360px">

<div
  v-motion
  :initial="{ opacity: 1 }"
  :enter="{ opacity: 1 }"
  :click-4="{ opacity: 0, transition: { duration: 350 } }"
  class="absolute left-0 w-full px-10 mech-list"
  style="top: 0px"
>

<v-clicks at="1">

- **`DYLD_INTERPOSE`** · troca o simbolo antes da `main()` sequer executar, ou seja, nem envolve o kernel
- **`task_for_pid()`** · pede pro kernel a task_port do PID alvo, mas via uma mach trap (id `-45`)
- **`task_read_for_pid()`** · mesmo esquema, pede pro kernel a task_port, mas via uma syscall (id `539`)

</v-clicks>

</div>

<div
  v-motion
  :initial="{ opacity: 0 }"
  :enter="{ opacity: 0 }"
  :click-4="{ opacity: 1, transition: { duration: 500, delay: 250 } }"
  class="absolute left-0 w-full px-14"
  style="top: 0px"
>

<div class="fbox green">task_for_pid(mach_task_self(), pid, &amp;port)</div>
<div class="farrow">trap <span class="fsw">-45</span> &nbsp;·&nbsp; user → kernel</div>
<div class="fbox blue">mac_proc_check_get_task(cred, &amp;pident, TASK_FLAVOR_CONTROL)</div>
<div class="farrow">send right &nbsp;·&nbsp; kernel → user</div>
<div class="fbox green">mach_vm_read(port, addr, size, &amp;data, &amp;count)</div>
<div class="farrow">MIG &nbsp;·&nbsp; user → kernel</div>
<div class="fbox grey">target vm_map &nbsp;—&nbsp; never scheduled</div>

<div class="xnusrc">
  <code>osfmk/mach/mach_traps.h</code> &nbsp;·&nbsp;
  <code>bsd/kern/kern_proc.c</code> &nbsp;·&nbsp;
  <code>osfmk/mach/mach_vm.defs</code>
</div>

</div>

</div>

<style>
.mech-list ul {
  font-size: 0.82rem;
  line-height: 1.5;
}
.fbox {
  text-align: center;
  font-size: 0.7rem;
  padding: 0.5em 0.6em;
  border: 1px solid;
  border-radius: 2px;
}
.fbox.green {
  border-color: #00ff41;
  background: rgba(0, 255, 65, 0.08);
  color: #b7ffc9;
}
.fbox.blue {
  border-color: #3b82f6;
  background: rgba(59, 130, 246, 0.1);
  color: #b9d2ff;
}
.fbox.grey {
  border-color: #6b7280;
  background: rgba(107, 114, 128, 0.1);
  color: #c9ccd1;
}
.farrow {
  text-align: center;
  font-size: 0.6rem;
  opacity: 0.55;
  padding: 0.28em 0;
}
.farrow::before {
  content: '↓';
  display: block;
  font-size: 0.9rem;
  line-height: 1;
}
.fsw {
  color: #00ff41;
}
</style>

<!--
Framing slide. The question the whole talk answers: what IS a debugger, mechanically?

Three answers, increasing in privilege:

1. DYLD_INTERPOSE — not really debugging at all. You rewrite the process from the
   inside before main() runs. No kernel involvement, no permission check, nothing to
   entitle. The next slide's clip points it at xpc_pipe_routine (xpc_spy.c) and
   reads what the process sends down that XPC pipe.

2. task_for_pid() — now you are asking the kernel for authority over someone else.
   Mach trap -45. This is where the entitlement story starts.

3. task_read_for_pid() — same question, least privilege. Syscall 539.

Then the diagram. The point to land: the target process NEVER RUNS during any of this.
It is grey because it is passive — it never executes a single instruction on the
debugger's behalf. Everything happens in the debugger's context (green, the hddb
path) or the kernel's
(blue). Each colour change is a context switch.

Note mach_vm_read's first parameter is typed vm_map_read_t, not task_t —
the flavor hierarchy from the next slide is already visible in the signature.
-->

---

# antes do kernel: só trocar a função

<div class="text-sm op-60 -mt-3 mb-4">o <code>dyld</code> troca <code>xpc_pipe_routine</code> antes da <code>main()</code> — e o XPC que passa por esse funil, a gente lê</div>

<DemoClip cast="xpc-spy.cast" kind="dyld" banner="DYLD_INTERPOSE · xpc_pipe_routine — sem task port, sem kernel" />

<div class="text-xs op-60 mt-3">
  repara: <code>xpc &gt;&gt;</code> o pedido &nbsp;·&nbsp; <code>xpc &lt;&lt;</code> a resposta inteira
  &nbsp;·&nbsp; o símbolo é exportado, mas <span class="text-[#e7c44d]">nenhum header declara</span>
</div>

<!--
The gentlest of the three answers from the previous slide, and the only one
that never asks the kernel for anything - and instead of a toy, a real tip
right at the start. Recorded with ./record.sh xpc_spy; reproduce with
./xpc_spy_demo.sh or demo.sh d10, after ./build.sh.

What plays, two beats:
  1. dyld_info -exports libxpc.dylib: _xpc_pipe_routine is exported (the SDK's
     libxpc.tbd lists it too), but no header declares it - nothing in
     /usr/include. You write the prototype yourself.
  2. DYLD_INSERT_LIBRARIES=./xpc_spy.dylib ./xpc_probe root. xpc_probe only
     calls getpwnam("root"); libinfo turns that into an XPC round trip to
     opendirectoryd, and our hook prints both sides:
       xpc >>  getpwnam, name=root
       xpc <<  root's whole passwd record
     Root on purpose: same reply on every Mac, nobody's personal data.

xpc_spy.c is 37 lines: a __DATA,__interpose entry that tells dyld "when anyone
calls xpc_pipe_routine, call spy_xpc_pipe_routine instead". The spy prints the
request, calls the real one, prints the reply. Nothing debugged this process;
dyld rewired it while loading it.

Do NOT say "all XPC". Measured on this machine: the hook sees calls that reach
xpc_pipe_routine from outside libxpc - here libinfo's user lookups (getpwnam,
getpwuid -> opendirectoryd). A CFPreferences read and a raw xpc_connection round
trip to cfprefsd never reached it. ./xpc_spy_demo.sh shows both: getpwnam lights
the hook, ./xpc_probe --connection gets its reply with the hook silent. Most app
XPC (xpc_connection, NSXPCConnection) is not this pipe, or calls it inside
libxpc where interposing cannot reach. If someone asks "does this see all XPC?",
the answer is no: the second run in xpc_spy_demo.sh is the proof, and the
backup slide "o funil não é todo XPC" has the full table (./xpc_paths.sh).

What it does show: one exported, undeclared function, swapped before main(),
and you read a system daemon's request and reply - no task_for_pid, no csflags,
no entitlement, no kernel.

The signature, if asked: no public header has it, but Apple's own open source
calls it. Libinfo's lookup.subproj/ds_module.c (apple-oss-distributions/Libinfo)
does rc = xpc_pipe_routine(od_pipe, payload, &reply) with an int rc, an
xpc_pipe_t and an xpc_object_t reply. That pins it down as
int (xpc_pipe_t, xpc_object_t, xpc_object_t *), and it is the exact call our
hook catches in this clip.

This works because xpc_probe has no library validation. On target-hardened an
inserted dylib is refused (CS_FORCED_LV, the bit slide) - do not explain yet,
the map's dashed box comes back in the recap.

The trick comes back at the end: Project Zero's loader interposed
xpc_copy_entitlements_for_self - another XPC function, the same move.
-->

---

# talk is cheap

<div class="text-sm op-60 -mt-3 mb-4">lendo a senha da memória de outro processo — e o mesmo comando no hardened</div>

<DemoClip cast="d4-reveal.cast" kind="hddb" banner="hddb read · task_for_pid + mach_vm_read" />

<div class="text-xs op-60 mt-3">
  repara: a senha em claro &nbsp;·&nbsp; depois, no hardened:
  <span class="text-[#3b82f6]">(os/kern) failure (0x5)</span>
</div>

<!--
"Talk is cheap, show me the code": the first time the audience watches a task
port do something. One clip, two halves - ./reveal_password.sh, then
./reveal_password.sh "" target-hardened (demo.sh d4 then d5).

First half: the script computes the address (__const offset plus the live
__TEXT base), then hddb read pulls 40 bytes out of the running target and XORs
them with "azeroth": amindneedsbookslikeaswordneedsawhetstone. The target never
runs on our behalf.

Second half: same command against target-hardened:
task_for_pid(...): (os/kern) failure (0x5). It is blue because it is the kernel
saying no. Do not explain why yet; that is the next slide's question.

The static-binary demo (nm / otool / disarm, demo.sh d2) is cut for this event.
If asked how the offset was found, docs/notes.txt sections 1-6.
-->

---
clicks: 1
---

# mas o que bloqueou a gente?

<div class="text-sm op-60 -mt-3 mb-3">mesma syscall, mesma trap, porém entitlements diferentes</div>

<div class="relative w-full" style="height: 350px">

<div
  v-motion
  :initial="{ opacity: 1 }"
  :enter="{ opacity: 1 }"
  :click-1="{ opacity: 0, transition: { duration: 350 } }"
  class="absolute inset-0 grid grid-cols-2 gap-6 blocked"
>

<div>

```text
$ codesign -d --entitlements - /usr/bin/vmmap

[Key] com.apple.system-task-ports.read
[Key] com.apple.system-task-ports.read.safe
[Key] com.apple.private.dt.instruments…
[Key] com.apple.rootless.datavault.metadata
```

<div class="text-xs op-70 mt-3 leading-relaxed">
  <span class="text-[#00ff41]">.read.safe</span> não é documentada abertamente pela Apple —
  pelo menos tu não acha ela no XNU OSS. Quem da o enforce é o AMFI.
  Tu também acha esse entitlement em outras ferramentas da Apple como:
  <code>vmmap</code>, <code>leaks</code>, <code>heap</code>,
  <code>sample</code>.
</div>

</div>

<div>

```text
$ codesign -d --entitlements - ./hddb

Executable=/Users/horaddrim/labs/hddb
```

<div class="text-xs op-70 mt-3 leading-relaxed">
  Nada no <code>[Dict]</code>. Vazio porque não temos entitlements mesmo.
</div>

</div>

</div>

<div
  v-motion
  :initial="{ opacity: 0 }"
  :enter="{ opacity: 0 }"
  :click-1="{ opacity: 1, transition: { duration: 450, delay: 200 } }"
  class="absolute inset-0 grid grid-cols-2 gap-6 blocked"
>

<div>

```asm
libsystem_kernel.dylib`task_for_pid:
  mov  x16, #-0x2d   ; -45, o ID da Mach trap aqui
  svc  #0x80         ; aqui passamos o contexto pro kernel
  ret                ; x0 = the kern_return_t
```

<div class="text-xs op-70 mt-3 leading-relaxed">
  tudo que estamos conversando acontece dentro dessa chamada <code>svc</code>.
</div>

</div>

<div>

```text
(lldb) finish
(lldb) register read x0

vs target             x0 = 0x0   KERN_SUCCESS
vs target-hardened    x0 = 0x5   KERN_FAILURE
```

<div class="text-xs op-70 mt-3 leading-relaxed">
  Mesma tool, mesma API, mesmo PID. O registrador só serve pra nos mostrar a decisão que o kernel já tomou.
</div>

</div>

</div>

</div>

<style>
.blocked pre {
  font-size: 0.62rem !important;
  line-height: 1.5;
}
.blocked code {
  font-size: inherit;
}
</style>

<!--
The payoff slide for the whole entitlement thread.

Beat 1 — two codesign dumps. vmmap has a wall of entitlements; our tool has
literally no entitlements blob. That is the only difference that matters.

Kill the obvious objection before it is raised: it is NOT that vmmap asks for a
weaker flavor. I tested all four flavors from an unentitled binary against
target-hardened — control, read AND inspect all fail identically. Only
task_name_for_pid survives, and a name port gives you neither read nor write.
Asking for less does not get you more. vmmap wins on entitlements, full stop.

For a normal user, that table is SIP-independent: SIP on, SIP fully off and
`csrutil enable --without debug` give identical cells (./sip_matrix.sh). If
someone asks whether SIP changes the answer here, not for your process. For
root it does: the SIP slide.

.read.safe is worth dwelling on: it is not in Apple's public entitlement
documentation and it did not appear anywhere in the xnu source sweep, because
the check lives in AMFI, which is closed source. You only learn it exists by
running codesign against Apple's own tools.

Beat 2 — click. Now the mechanism, as lldb showed it. Breakpoint on task_for_pid lands on the
libSystem stub, which IS the trap: mov x16, #-45 then svc #0x80. That is the -45
from the earlier slide, in real ARM64, three instructions long.

This is where the x16 point lands, now that the trap/syscall table is out of
the opening (it is in backup): the kernel looks at the SIGN of x16. Negative
indexes the Mach trap table, positive the BSD syscall table -
task_read_for_pid is mov x16, #539 with the same svc #0x80.

Demo note: run ./lldb_trap_demo.sh here. si, si, finish, register read x0.
Run it twice — once against target, once against target-hardened — and the only
thing that changes is x0.
-->

---
clicks: 4
---

# de onde veio esse portão

<div class="text-sm op-60 -mt-3 mb-8">o gate do <code>task_for_pid</code>, release a release</div>

<div class="tl">

<div class="tl-st" v-click="1"><div class="tl-d">Darwin 8</div><div class="tl-dot" /><div class="tl-n">Tiger · 2005</div><div class="tl-w">mesmo uid ou root</div></div>
<div class="tl-st" v-click="1"><div class="tl-d">Darwin 9</div><div class="tl-dot" /><div class="tl-n">Leopard · 2007</div><div class="tl-w">upcall pro <code>taskgated</code></div></div>
<div class="tl-st" v-click="2"><div class="tl-d">Darwin 14</div><div class="tl-dot" /><div class="tl-n">Yosemite · 2014</div><div class="tl-w">SIP chega, desligado</div></div>
<div class="tl-st" v-click="2"><div class="tl-d">Darwin 15</div><div class="tl-dot" /><div class="tl-n">El Capitan · 2015</div><div class="tl-w">SIP ligado por padrão</div></div>
<div class="tl-st" v-click="3"><div class="tl-d">Darwin 18</div><div class="tl-dot" /><div class="tl-n">Mojave · 2018</div><div class="tl-w">hardened runtime</div></div>
<div class="tl-st" v-click="3"><div class="tl-d">Darwin 20</div><div class="tl-dot" /><div class="tl-n">Big Sur · 2020</div><div class="tl-w">flavors + syscalls <code>538</code>/<code>539</code></div></div>
<div class="tl-st" v-click="4"><div class="tl-d">Darwin 21</div><div class="tl-dot" /><div class="tl-n">Monterey · 2021</div><div class="tl-w">entitlement <code>.control</code></div></div>
<div class="tl-st now" v-click="4"><div class="tl-d">Darwin 25</div><div class="tl-dot" /><div class="tl-n">macOS 26 · hoje</div><div class="tl-w">a trap <code>-45</code> continua lá</div></div>

</div>

<div class="xnusrc mt-10">
  <code>xnu-792 · 1228 · 2782 · 3247 · 4903 · 7195 · 8019</code> &nbsp;·&nbsp; docs/notes.txt §22–23
</div>

<style>
.tl {
  position: relative;
  display: grid;
  grid-template-columns: repeat(8, 1fr);
  gap: 0.3rem;
}
.tl::before {
  content: '';
  position: absolute;
  left: 0;
  right: 0;
  top: 32px;
  height: 1px;
  background: var(--matrix-green-dim);
}
.tl-st {
  position: relative;
  text-align: center;
}
.tl-d {
  height: 22px;
  font-size: 0.66rem;
  color: var(--matrix-green);
}
.tl-dot {
  width: 10px;
  height: 10px;
  margin: 5px auto 10px;
  border-radius: 50%;
  background: var(--matrix-green);
  box-shadow: 0 0 8px rgba(0, 255, 65, 0.6);
}
.tl-st.now .tl-dot {
  background: #3b82f6;
  box-shadow: 0 0 10px rgba(59, 130, 246, 0.8);
}
.tl-n {
  font-size: 0.6rem;
  opacity: 0.7;
}
.tl-w {
  margin-top: 0.4em;
  font-size: 0.64rem;
  line-height: 1.45;
  color: var(--matrix-green);
}
.tl-w code {
  padding: 0;
  border: none;
  background: none;
  font-size: inherit;
}
</style>

<!--
Four beats, two stations per click. Every station was checked against an xnu
release tag (docs/notes.txt sections 22-23), not memory.

1. The gate is born. Tiger (xnu-792): task_for_pid works if you are the same
   uid, or root. That is all. Leopard (xnu-1228) adds task_for_pid_posix_check
   and, for non-root callers, an upcall to the target's task access server -
   taskgated. xnu-1228 calls it check_task_access; later xnu names the upcall
   __KERNEL_WAITING_ON_TASKGATED_CHECK_ACCESS_UPCALL__. Leopard also adds the
   MAC hook mac_proc_check_get_task, the same one on the mechanism slide.

2. SIP. The code ships in Yosemite (xnu-2782, csr.h) but switched off:
   csr_allow_all = 1 unless you boot with rootless=1. El Capitan (xnu-3247)
   flips the default. CSR_ALLOW_TASK_FOR_PID is bit 2 of the very first csr.h.
   Measured today (docs/sip_research.md): that bit alone, via `csrutil enable
   --without debug`, gives root every task port, launchd included, and lets
   Apple's entitled lldb attach to a hardened target even as a normal user. It
   never helps an unentitled tool like ours.

3. Hardened runtime and flavors. CS_RUNTIME (0x10000) first appears in Mojave
   (xnu-4903); it is absent in High Sierra. Big Sur (xnu-7195) splits the task
   port into flavors - TASK_FLAVOR_CONTROL, READ, INSPECT, NAME - and adds
   syscalls 538/539 next to the trap.

4. Entitlements, and today. com.apple.system-task-ports.control shows up in
   xnu's own test entitlements at Monterey (xnu-8019); Big Sur's tests only use
   the bare com.apple.system-task-ports. The enforcement lives in AMFI, which is
   closed source, so that is the best date open source gives. And today, on
   macOS 26: task_for_pid is still mov x16, #-45 / svc #0x80. Nothing was ever
   dropped. Every release added a layer.

The x16 sign point lands here if it has not already: negative x16 indexes the
Mach trap table, positive indexes the BSD syscall table. Same svc.

Left off the slide because unverified: when task_for_pid-allow appeared
(taskgated checked it in userspace, nothing in xnu), and the dates of the .read,
.name.safe and .token.read suffixes. .read is on vmmap today (measured), but
there is no release date for it.
-->

---
clicks: 2
---

# no fim das contas, é um bit

<div class="text-sm op-60 -mt-3 mb-4">o kernel decide no <code>exec()</code></div>

<div class="cspipe">
  <span class="csbox sig">assinatura + entitlements</span>
  <span class="csarrow">→</span>
  <span class="csbox amfi">AMFI + kernel &nbsp;·&nbsp; <code>exec()</code></span>
  <span class="csarrow">→</span>
  <span class="csbox word">csflags</span>
</div>

<div class="text-xs op-55 mt-2 mb-4">
  quem lê: o kernel (gate do <code>task_for_pid</code>)
  &nbsp;·&nbsp;
  o <code>dyld</code> (honra ou ignora <code>DYLD_*</code>) — só lê, nunca escreve
</div>

<div class="csf">

| processo          | `csflags`    | bit que decide                        |
| ----------------- | ------------ | ------------------------------------- |
| `target`          | `0x22000205` | `CS_GET_TASK_ALLOW`                   |
| `target-hardened` | `0x22011311` | `CS_RUNTIME` · `CS_FORCED_LV`         |
| `launchd`         | `0x26015b11` | `CS_RESTRICT` · `CS_PLATFORM_BINARY`  |

</div>

<div class="xnusrc">
  <code>osfmk/kern/cs_blobs.h</code>
</div>

<div v-click="1" class="mt-7 text-sm">
  <span class="op-60"> bit</span> <span class="text-[#00ff41]">0x4</span>
  <span class="op-60"> presente → </span><code>task_for_pid</code><span class="op-60"> passa</span>
  &nbsp;·&nbsp;
  <span class="op-60"> ausente → </span><span class="text-[#ff6b6b]">KERN_FAILURE</span>
</div>

<div v-click="2" class="mt-3 text-sm">
  <span class="op-60"> bit</span> <span class="text-[#00ff41]">0x10</span>
  <span class="op-60"> bloqueia </span><code>DYLD_INSERT_LIBRARIES</code><span class="op-60">
  — quem seta é o AMFI, não o </span><code>codesign -o runtime</code>
</div>

<style>
.csf table {
  font-size: 0.72rem;
}
.csf th,
.csf td {
  padding: 0.4em 0.8em;
}
/* Not .pb/.pa — UnoCSS generates those as padding utilities. */
.cspipe {
  display: flex;
  align-items: center;
  gap: 0.6em;
  font-size: 0.62rem;
}
.csbox {
  border: 1px solid;
  border-radius: 2px;
  padding: 0.35em 0.7em;
}
.csbox.sig {
  border-color: #6b7280;
  color: #c9ccd1;
}
.csbox.amfi {
  border-color: #3b82f6;
  color: #b9d2ff;
  background: rgba(59, 130, 246, 0.1);
}
.csbox.word {
  border-color: #00ff41;
  color: #00ff41;
  background: rgba(0, 255, 65, 0.08);
}
.csarrow {
  opacity: 0.45;
}
</style>

<!--
The payoff. Everything in this talk collapses into one 32-bit word that AMFI
writes at exec time and csops(CS_OPS_STATUS) reads back.

Read the table left to right, then land the two clicks.

Click 1 — CS_GET_TASK_ALLOW is 0x4. target has it, target-hardened does not.
That single bit is the entire difference between the demo working and printing
KERN_FAILURE. With SIP on: not root, not the flavor you asked for. One bit.
(Root only changes the answer once SIP's debug switch is off - the SIP slide.)

Click 2 — the nuance that makes this slide worth its time. "Hardened runtime
blocks DYLD_INSERT_LIBRARIES" is the folk answer and it is wrong in an
interesting way.

codesign -o runtime sets exactly ONE bit on disk: CS_RUNTIME (0x10000). Look at
the CD: flags=0x10002(adhoc,runtime). Nothing else. It does NOT set CS_RESTRICT
(0x800), it does NOT set CS_REQUIRE_LV (0x2000).

What actually blocks the insertion on this machine is CS_FORCED_LV (0x10) —
library validation — and AMFI adds it AT EXEC, derived from CS_RUNTIME, along
with CS_HARD (0x100) and CS_ENFORCEMENT (0x1000). That is why the flags word
(0x22011311) has four bits the signature never carried.

Proof that it is derived and not signed in: the CodeDirectory patch two slides
from now clears CS_RUNTIME alone, and all three of those bits disappear with it.

So the honest phrasing on stage: hardened runtime does not block dyld insertion
by itself — it makes AMFI force library validation, and THAT blocks it. Name the
bit, not the feature. CS_RESTRICT never appears on our binary at all; it is
launchd's bit (0x800), which is a different story: a platform binary.

I MEASURED THE OTHER SIDE OF THIS. With SIP disabled, AMFI does NOT set
CS_FORCED_LV — target-hardened came up 0x22010001 and the interpose hook fired
happily against it. Same binary, same signature, same codesign -o runtime. If
someone in the audience tries this on a machine with SIP off and gets the
opposite result, that is why, and it is worth saying out loud: the code
signature is identical, only the AMFI policy changed. It is not the debug
switch: with only `csrutil enable --without debug`, CS_FORCED_LV stays and the
hook stays blocked.

If asked about libsystem_secinit (the Project Zero fuzzing article): that is the
App Sandbox, a userspace library initializer that decides whether to contact
secinitd for a sandbox profile. It is NOT the hardened runtime. Both read the
same entitlements blob, but AMFI enforces in the kernel at exec while secinit
runs in userspace before main(). Nice symmetry worth mentioning: P0's workaround
was to interpose xpc_copy_entitlements_for_self — the same DYLD_INTERPOSE trick
from the first demo, pointed at the security layer itself.

Reproduce: ./csflags <pid> against target, target-hardened and 1 (demo.sh d8).
The table on the slide is that output.

QUEM ESCREVE: nobody in userspace. AMFI plus the kernel parse the CodeDirectory
at exec() and write the word there. Careful with "once", because I measured
otherwise: attaching a debugger makes the KERNEL rewrite it — CS_DEBUGGED and
CS_INVALID_ALLOWED go on, CS_KILL comes off (0x22000205 -> 0x32000025 on
target). Still nothing in userspace writing it, but it is not frozen at exec
either. The debrief after the hddb clip has the full table: plant it here, pay it off there. The entitlement-derived bits are even grouped
in xnu as CS_ENTITLEMENT_FLAGS = CS_GET_TASK_ALLOW | CS_INSTALLER |
CS_DATAVAULT_CONTROLLER | CS_NVRAM_UNRESTRICTED. 0x4 can only come from a signed
entitlements blob.

QUEM LE: the kernel itself, for the task_for_pid gate — and dyld, which is a
pure consumer. xnu's own comment on CS_RESTRICT is literally "tell dyld to treat
restricted", and dyld exports dyld_process_is_restricted(). dyld never writes
these flags; it is told.
-->

---
clicks: 1
---

# e o lldb? aí sim o hardened runtime morde

<div class="text-sm op-60 -mt-3 mb-5">mesmo comando, mesmo <code>debugserver</code> — o alvo é que muda</div>

<div class="grid grid-cols-2 gap-6 attach">

<div>

```text
$ lldb -b -o run -- ./target <pass>

p_flag=0x00005806  P_TRACED=1
  0x00000800  P_TRACED
  0x00001000  P_DISABLE_ASLR
csflags=0x32000025
  0x00000020  CS_INVALID_ALLOWED
  0x10000000  CS_DEBUGGED
```

<div class="text-xs op-70 mt-3 leading-relaxed">
  o binário decodifica as duas palavras sozinho — e as duas mudaram.
</div>

</div>

<div>

```text
$ lldb -b -o run -- ./target-hardened <pass>

error: attach failed
(Not allowed to attach to process.)
```

<div class="text-xs op-70 mt-3 leading-relaxed">
  o <code>debugserver</code> é entitled — e mesmo assim o AMFI recusa.
</div>

</div>

</div>

<div v-click="1" class="mt-7 text-sm">
  <span class="op-60">o alvo não tem entitlement nenhum pra isso — quem decide é o
  </span><code>CS_RUNTIME</code><span class="op-60"> gravado no </span><code>exec()</code>
</div>

<style>
.attach pre {
  font-size: 0.62rem !important;
  line-height: 1.5;
}
</style>

<!--
The beat this deck did not have until SIP got turned back on. Worth the minute.

Two lldb runs, same flags, same debugserver. Against target it attaches. Against
target-hardened: "attach failed (Not allowed to attach to process)".

WHY THIS IS THE INTERESTING ONE. debugserver carries
com.apple.private.cs.debugger — it is the most entitled debugging thing on the
machine, and it still gets told no. So this is not the entitlement story from the
last two slides running again. The decision is on the TARGET side: AMFI wrote
CS_RUNTIME at exec, and a hardened-runtime process without
com.apple.security.cs.debugger (or get-task-allow) is simply not debuggable.
With SIP on, the attacker being privileged does not enter into it: lldb as root
is refused too.

Left column ties back to the anti-debug clip: P_TRACED is lit, detect_debugger()
notices and prints "debugger detected". Same run, two different layers watching each other — the
kernel let lldb in, and the process can still see that it happened.

Plant, do not explain: csflags=0x32000025 on the left comes back at the end as
row 4 of the debrief table. CS_DEBUGGED and CS_INVALID_ALLOWED on, CS_KILL off
— ptrace's doing, not the hardened runtime's. Just let them see the word moved.

HONESTY, and it matters because someone will try this at home: on a machine with
SIP DISABLED this slide does not exist. I measured it — with SIP off lldb
attaches to target-hardened perfectly happily. The exact switch is "Debugging
Restrictions" (CSR_ALLOW_TASK_FOR_PID): `csrutil enable --without debug` alone
lets lldb in, even as a normal user, with the csflags word unchanged and
CS_RUNTIME still set. Same binary, same signature. If you demo this, confirm `csrutil status`
says enabled first.

Do not oversell it either: this blocks the DEBUGGER. reveal_password.sh against
target-hardened fails for a completely different reason (no CS_GET_TASK_ALLOW),
and it failed with SIP off too. Two separate gates, and the next slide separates
them cleanly by turning this one off with a single byte.

Reproduce: lldb -b -o run -o quit -- ./target-hardened <pass>, then the same
against ./target. Nothing else needed. sip_matrix.sh records the same row.
-->

---
layout: two-cols-header
layoutClass: gap-8
clicks: 4
---

# tentando atacar essa flag diretamente rola?

<div class="text-sm op-60 -mt-3 mb-4">quatro tentativas — uma funciona, e uma funciona pela metade</div>

::left::

<v-clicks>

- <span class="no">✗</span> &nbsp;`csops(CS_OPS_SET_STATUS)`
  - o kernel mascara a entrada: só bits de hardening
- <span class="no">✗</span> &nbsp;`mach_vm_write` na flag
  - csflags mora no kernel, não no processo
- <span class="half">~</span> &nbsp;patchear o CodeDirectory
  - limpa `CS_RUNTIME` — volta o `lldb`, mas o `0x4` continua ausente
- <span class="yes">✓</span> &nbsp;`codesign -s - --entitlements`
  - reassina; AMFI relê no próximo `exec()`

</v-clicks>

::right::

<div class="relative w-full atk" style="height: 300px">

<div v-click="[1, 2]" class="absolute inset-0">

```c
/* only allow setting a subset
   of all code sign flags */
flags &= CS_HARD | CS_EXEC_SET_HARD |
         CS_KILL | CS_EXEC_SET_KILL |
         CS_RESTRICT | CS_REQUIRE_LV |
         CS_ENFORCEMENT |
         CS_EXEC_SET_ENFORCEMENT;

proc_csflags_set(p, flags);
```

<div class="text-xs op-70 mt-2 leading-relaxed">
  é um <span class="text-[#00ff41]">OR</span>, nunca um assign — e
  <code>CS_GET_TASK_ALLOW</code> sequer aparece na máscara.
</div>

<div class="xnusrc"><code>bsd/kern/kern_proc.c</code></div>

</div>

<div v-click="[2, 3]" class="absolute inset-0">

```text
$ ./hddb write <pid> <addr> ...

  csflags  →  struct proc, no kernel
  vm_map   →  o que mach_vm_write alcança
```

<div class="text-xs op-70 mt-2 leading-relaxed">
  não tem endereço pra mirar. é um problema "do ovo e da galinha": pra escrever eu precisaria
  justamente do task port que estou tentando conseguir.
</div>

<div class="xnusrc"><code>bsd/sys/proc_internal.h</code></div>

</div>

<div v-click="[3, 4]" class="absolute inset-0">

```text
CD flags   0x00010002  →  0x00000002

csflags    0x22011311  →  0x22000201
codesign --verify      →  valid on disk
lldb / DYLD_INSERT     →  voltaram
task_for_pid           →  0x5 ainda
```

<div class="text-xs op-70 mt-2 leading-relaxed">
  um byte flipa <code>CS_RUNTIME</code>, <code>CS_FORCED_LV</code>,
  <code>CS_HARD</code> e <code>CS_ENFORCEMENT</code> — e não adiciona
  entitlement nenhum.
</div>

</div>

<div v-click="[4, 5]" class="absolute inset-0">

```text
$ codesign -s - -f -o runtime \
    --entitlements src/get-task-allow.plist th-gta

csflags   0x22010005
          CS_RUNTIME + CS_GET_TASK_ALLOW
task_for_pid            →  kr = 0
```

<div class="text-xs op-70 mt-2 leading-relaxed">
  hardened runtime <span class="text-[#00ff41]">e</span> debugável ao mesmo
  tempo. é exatamente um debug build do Xcode.
</div>

</div>

</div>

<style>
.col-left ul {
  font-size: 0.76rem;
  line-height: 1.45;
}
.col-left ul > li {
  padding-left: 0;
  margin: 0.55em 0;
}
.col-left ul > li::before {
  content: none;
}
.col-left ul ul > li {
  margin: 0.1em 0 0 1.6em;
  font-size: 0.92em;
  opacity: 0.75;
}
.no {
  color: #ff6b6b;
}
.yes {
  color: #00ff41;
}
.half {
  color: #e7c44d;
}
.atk pre {
  font-size: 0.6rem !important;
  line-height: 1.5;
}
.atk code {
  font-size: inherit;
}
</style>

<!--
The "can I just attack the flag" slide. Answer: the flags are a one-way ratchet.

WHAT csflags IS — one 32-bit word per process, written once by AMFI plus the
kernel at exec() from the code signature, then read by everyone who cares. It is
not configuration. There is no API to relax it.

1. csops(CS_OPS_SET_STATUS) — the snippet on the right is the real xnu code, with
   Apple's own comment. Two independent reasons it cannot help: the mask contains
   only hardening bits (CS_GET_TASK_ALLOW and CS_RUNTIME are not in it), and
   proc_csflags_set is defined as
       proc_csflags_update(p, proc_getcsflags(p) | flags)
   an OR. There IS a proc_csflags_clear that ANDs with ~flags, but it is
   kernel-internal and unreachable from the csops path. The ops list tells the
   same story: MARKHARD, MARKKILL, MARKRESTRICT all exist; the only clear-ops are
   CLEARINSTALLER, CLEAR_LV and CLEARPLATFORM — and CLEARPLATFORM is annotated
   DEVELOPMENT-only, so it is not in a release kernel.

2. mach_vm_write into the target — cannot help even in principle. csflags is kernel proc
   state, not memory in the target's address space, so mach_vm_write has nothing
   to aim at. And it is circular: you would need the task port you are trying to
   obtain in order to write anything at all.

3. Patching the CodeDirectory — I actually did this, and this is the beat of
   the slide. Work on a COPY. The flags field is a big-endian u32 at offset 12 of
   the CodeDirectory blob; find the blob through LC_CODE_SIGNATURE (dataoff) plus
   the superblob index. Clear CS_RUNTIME: 0x00010002 -> 0x00000002.

   THE ORDER, walked through on the slide (reproduce it on a copy of
   target-hardened); it is worth the time because it undoes the previous slide
   in one byte:

     a) unpatched target-hardened  — lldb says "Not allowed to attach to
        process", interpose prints "access denied"
     b) flip the bit
     c) the SAME binary — lldb attaches ("debugger detected"), interpose fires
        ("hello" + "access granted")
     d) codesign --verify -vvv still says "valid on disk" and "satisfies its
        Designated Requirement". It does not notice.

   csflags on the patched copy: 0x22000201. Clearing ONE bit took CS_FORCED_LV,
   CS_HARD and CS_ENFORCEMENT with it, because AMFI derives all three from
   CS_RUNTIME at exec. That is the cleanest evidence in the talk that those bits
   are policy, not signature.

   WHY IT WORKS, say it before someone asks: this is an adhoc signature. There is
   no CMS blob over the CodeDirectory, so a modified CD is just a different,
   equally valid adhoc identity. A Developer-ID-signed binary would fail here.
   Do NOT let this land as "code signing is broken".

   AND THE HALF THAT FAILS — task_for_pid STILL returns 0x5 against the patched
   copy. All four flavors still fail exactly as before; only task_name_for_pid
   survives. No CD flag flip adds an entitlement, and 0x4 can only come from a
   signed entitlements blob. So: CS_RUNTIME gates the DEBUGGER, the
   get-task-allow entitlement gates task_for_pid. Two mechanisms, and this is the
   single best piece of evidence that they are separate — lldb gets in, our tool
   still does not.

4. codesign — works because it is the only path that goes back through the
   supported pipeline: new signature on disk, AMFI re-reads it at the next
   exec(), kernel writes a new csflags word. Measured, keeping hardened runtime
   ON and adding the entitlement:
       th-gta  csflags = 0x22010005   CS_RUNTIME *and* CS_GET_TASK_ALLOW
   and task_for_pid succeeded. The two flags are orthogonal. That is exactly what
   an Xcode debug build of a hardened app looks like.

Everything on this slide is measured with SIP ENABLED, on a stock machine. The
csflags numbers under SIP off are different (target-hardened is 0x22010001
there, without the AMFI-derived bits) but every conclusion on this slide holds
either way.
-->

---
clicks: 1
---

# e como eu sei disso? desliguei o SIP e refiz tudo

<div class="text-sm op-60 -mt-3 mb-4">mesmo binário, mesma assinatura — três configurações de SIP, usuário e root</div>

<div class="sipt">

| medição                                        | SIP on                                | só `--without debug`                     | SIP off                                  |
| ---------------------------------------------- | ------------------------------------- | ---------------------------------------- | ---------------------------------------- |
| `task_for_pid` · usuário → hardened, `launchd` | <span class="no">recusa</span>        | <span class="no">recusa</span>           | <span class="no">recusa</span>           |
| `task_for_pid` · **root** → hardened, `launchd` | <span class="no">recusa</span>        | <span class="yes">todas as portas</span> | <span class="yes">todas as portas</span> |
| `lldb` (usuário) → `target-hardened`           | <span class="no">attach failed</span> | <span class="yes">anexa</span>           | <span class="yes">anexa</span>           |

</div>

<div class="text-xs op-55 mt-4 leading-relaxed">
  <code>--without debug</code> relaxa só <code>CSR_ALLOW_TASK_FOR_PID</code> (<code>0x4</code>), e o <code>csflags</code> não muda
  &nbsp;·&nbsp; SIP off inteiro também tira <code>FORCED_LV HARD KILL ENFORCEMENT</code> no <code>exec()</code>, e o <code>DYLD_INSERT</code> passa
  &nbsp;·&nbsp; reproduz: <code>./sip_matrix.sh</code> e <code>sudo ./sip_matrix.sh</code>
</div>

<div v-click="1" class="mt-6 text-sm">
  <span class="op-60">um bit — </span><code>CSR_ALLOW_TASK_FOR_PID</code><span class="op-60"> — é o portão do </span><span class="text-[#3b82f6]">root</span><span class="op-60"> e do </span><span class="text-[#e7c44d]">lldb da Apple</span><span class="op-60">, não o da sua ferramenta</span>
</div>

<style>
.sipt table {
  font-size: 0.6rem;
}
.sipt th,
.sipt td {
  padding: 0.35em 0.6em;
}
.sipt td:first-child {
  opacity: 0.75;
}
.sipt .no {
  color: #3b82f6;
}
.sipt .yes {
  color: #00ff41;
  opacity: 0.85;
}
</style>

<!--
The methodology slide, and the answer to two questions this audience will ask:
"e se eu usar sudo?" and "e se eu desligar o SIP?". Everything on it comes out
of one script: ./sip_matrix.sh as the user, then sudo ./sip_matrix.sh. Full
tables in docs/sip_research.md, raw output in results/, and the five-row version of
this table (csflags and dyld as rows) is in the backup section.

How this table exists: the lab was first set up with SIP DISABLED, which is how
the original numbers were taken. Then I measured three configurations, each as
user and as root, on macOS 26.7.3: SIP on, `csrutil enable --without debug`,
and a full `csrutil disable`. Targets always run as the normal user; only the
caller changes. Confirm the machine first, always: `csrutil status`.

Row 1 - as a normal user, our unentitled tool never moves. SIP on, debug switch
off, SIP fully off: refused every time. The csflags bit decides (0x4, the
previous slides).

Row 2 - the one that changes. Root with SIP on gets nothing the user does not,
only a name port for launchd. Turn off ONE switch, "Debugging Restrictions",
which is CSR_ALLOW_TASK_FOR_PID, bit 2 of the very first csr.h, and root gets
every task port on the machine, launchd included. Not in open-source xnu: xnu
checks it only in host_set_special_port. The task_for_pid effect lives in AMFI.

Row 3 - lldb gets in with just the debug switch, even as a normal user, with
CS_RUNTIME still set on the target. debugserver is Apple-signed and entitled;
the switch lets that entitlement win. Our tool, as the same user, is still
refused (row 1). Same bit, different caller.

Footer, if asked about the hooks: --without debug leaves the csflags word
identical and the dyld hook blocked. Only the full disable drops CS_FORCED_LV,
CS_HARD, CS_KILL and CS_ENFORCEMENT at exec, and then DYLD_INSERT_LIBRARIES
fires on target-hardened. Some other switch does that; I did not isolate which.

Click 1, the one-liner: one bit, CSR_ALLOW_TASK_FOR_PID, is the gate for root
and for Apple's entitled lldb - not for your tool.

If asked "should I demo with SIP off?": no. Two different things move, and you
will draw conclusions that do not hold on anyone else's machine. Every number on
the other slides is SIP ON.
-->

---
clicks: 1
---

# então, recapitulando: quem barrou a gente

<div class="text-sm op-60 -mt-3 mb-2">o mesmo mapa, com a caixa aberta — cada caminho tem um bit que decide</div>

<div class="mx-auto" style="width: 86%">
<DebugMap full />
</div>

<div v-click="1" class="text-sm">
  <span class="op-60">no alvo que deixa (</span><code>0x4</code><span class="op-60">), </span><span class="text-[#e7c44d]">lldb</span><span class="op-60"> e </span><span class="text-[#00ff41]">hddb</span><span class="op-60"> passam — mas só um acende o </span><code>P_TRACED</code>
</div>

<!--
The recap, as the opening map with the box filled in. The nine-row table that
used to be here is in the backup section after "obrigado!" - pull it up if
someone asks about a specific row.

Read it path by path, pointing at the bit in the box:
  lldb            CS_RUNTIME on the target refuses the debugger, even though
                  debugserver is entitled ("e o lldb?").
  vmmap           passes on entitlements alone; a weaker flavor does not help
                  an unentitled tool ("mas o que bloqueou a gente?").
  hddb            needs 0x4 CS_GET_TASK_ALLOW on the target. Present on
                  target, absent on target-hardened.
  DYLD_INTERPOSE  never asks the kernel, but dyld reads CS_FORCED_LV and
                  refuses the insert.
  SIP             not our tool's gate: as a user, nothing moves. Its debug
                  switch is the gate for root and for Apple's entitled lldb,
                  and a full disable also loosens what AMFI derives at exec
                  (the SIP slide).

Click 1, the bridge into the climax: on a target that allows it, lldb and hddb
both get in. The difference is not whether they pass the gate but what they
leave behind. Only one of them lights P_TRACED.

Every number here is SIP ON.
-->

---
clicks: 4
---

# o nosso debugger: hddb

<div class="text-sm op-60 -mt-3 mb-4">o caminho verde do mapa — um task port e uma mensagem Mach</div>

<div class="hbox ours">hddb &nbsp;·&nbsp; <code>task_for_pid</code> + <code>task_set_exception_ports(EXC_MASK_BREAKPOINT)</code></div>

<div v-click="1">
<div class="harrow"><code>mach_vm_write</code> &nbsp;·&nbsp; <code>brk #0</code> &nbsp;<span class="op-60">0xd4200000</span></div>
<div class="hbox target">o alvo chama <code>check_passphrase</code> e executa o <code>brk</code></div>
</div>

<div v-click="2">
<div class="harrow"><code>EXC_BREAKPOINT</code> &nbsp;·&nbsp; a thread fica parada</div>
<div class="hbox kernel">kernel &nbsp;·&nbsp; a exceção vira uma mensagem Mach pra nossa porta</div>
</div>

<div v-click="3">
<div class="harrow"><code>mach_msg</code> &nbsp;·&nbsp; MIG <code>mach_exc_server</code></div>
<div class="hbox ours">hddb &nbsp;·&nbsp; lê registradores · restaura a instrução · responde</div>
</div>

<div v-click="4" class="mt-5 text-sm">
  <span class="op-60">nenhuma chamada a </span><code>ptrace</code><span class="op-60"> — o </span><code>P_TRACED</code><span class="op-60"> nunca acende</span>
</div>

<div class="xnusrc">
  <code>hddb.c</code> &nbsp;·&nbsp; 514 linhas &nbsp;·&nbsp;
  <code>osfmk/mach/mach_exc.defs</code>
</div>

<style>
.hbox {
  text-align: center;
  font-size: 0.68rem;
  padding: 0.45em 0.6em;
  border: 1px solid;
  border-radius: 2px;
}
.hbox code,
.harrow code {
  padding: 0;
  border: none;
  background: none;
  color: inherit;
  font-size: inherit;
}
.hbox.ours {
  border-color: #00ff41;
  background: rgba(0, 255, 65, 0.08);
  color: #00ff41;
}
.hbox.kernel {
  border-color: #3b82f6;
  background: rgba(59, 130, 246, 0.1);
  color: #b9d2ff;
}
.hbox.target {
  border-color: #6b7280;
  background: rgba(107, 114, 128, 0.1);
  color: #c9ccd1;
}
.harrow {
  text-align: center;
  font-size: 0.58rem;
  opacity: 0.55;
  padding: 0.22em 0;
}
.harrow::before {
  content: '↓';
  display: block;
  font-size: 0.85rem;
  line-height: 1;
}
</style>

<!--
The climax starts here: the green path on the map, up close. The recap ended
on "only one of them lights P_TRACED"; this slide shows why.

Colours from here to the end of the talk: green is our debugger, blue is the
kernel, grey is the target, amber is lldb and ptrace.

Walk the four boxes, one click each:

  1. hddb gets the task port (target has get-task-allow) and registers itself
     as the task's EXC_BREAKPOINT handler. No new privilege - the same task
     port from reveal_password.
  2. It writes brk #0 over the first instruction of check_passphrase. ARM64 has
     no int3; brk #0 is 0xd4200000, the same word lldb writes. The hold loop
     calls check_passphrase every 2s, so the target walks into it on its own.
  3. The kernel turns the exception into a Mach message to our port. The
     faulting thread stays stopped until someone replies. Exceptions on Darwin
     are Mach messages first; the BSD signal only happens if nobody claims it.
  4. MIG decodes the message, we read the registers, put the original
     instruction back and reply KERN_SUCCESS. BRK leaves the pc ON the brk, so
     there is nothing to rewind - the thread just re-executes the restored
     instruction.

Click 4 is the line to land: there is no ptrace anywhere in hddb.c. And
P_TRACED is the bit the anti-debug check reads. Then say what is next: the
same target, first with lldb, then with hddb.

If asked what it cannot do: it is one-shot. Re-arming needs a hardware single
step (ARM_DEBUG_STATE64) to get past the restored instruction. Also
single-threaded and no symbols. docs/notes.txt section 19.
-->

---

# primeiro, do jeito de sempre: lldb

<div class="text-sm op-60 -mt-3 mb-4">o alvo se checa sozinho: <code>P_TRACED</code> está aceso?</div>

<DemoClip cast="d3-lldb-detect.cast" kind="lldb" banner="lldb · ptrace" />

<div class="text-xs op-60 mt-3 lldbcap">
  repara: <code>P_TRACED=1</code> &nbsp;·&nbsp; <code>+CS_DEBUGGED</code> &nbsp;·&nbsp;
  <span class="text-[#ef4444]">debugger detected</span>
</div>

<style>
.lldbcap code {
  color: #e7c44d;
  border-color: rgba(231, 196, 77, 0.35);
  background: rgba(231, 196, 77, 0.08);
}
</style>

<!--
Clip 1 of the pair: ./lldb_demo.sh (demo.sh d3). Amber is the ptrace path from
here on.

What plays: lldb launches target, stops in detect_debugger, continue. The
target decodes both of its own flag words and gives up:

  p_flag=0x00005806  P_TRACED=1  p_debugger=0
  csflags=0x32000025   +CS_INVALID_ALLOWED  +CS_DEBUGGED
  debugger detected

Narrate over it, three beats:
  1. P_TRACED=1. That is the bit the anti-debug reads, and ptrace set it.
  2. p_debugger stays 0. It is the decoy.
  3. csflags changed too: CS_DEBUGGED on, CS_KILL off. Do not explain it yet -
     the table after the next clip does.

0x5806, not 0x5804: bit 0x2 is P_CONTROLT, there because the recording ran in a
terminal.
-->

---

# agora o nosso: hddb

<div class="text-sm op-60 -mt-3 mb-4">mesmo alvo, mesmo breakpoint — sem ptrace</div>

<DemoClip cast="d9-hddb-break.cast" kind="hddb" banner="hddb · porta de exceção Mach, sem ptrace" />

<div class="text-xs op-60 mt-3">
  repara: <code>*** trapped ***</code> &nbsp;·&nbsp; <code>P_TRACED=0</code> &nbsp;·&nbsp;
  o alvo segue vivo
</div>

<!--
Clip 2 of the pair: ./breakpoint_demo.sh (demo.sh d9), recorded against a
FRESH target. Green is our debugger.

What plays:

  saved           0xd10203ff
  wrote           0xd4200000  (brk #0)
  *** trapped ***
  exception       6  (EXC_BREAKPOINT)
  restored        0xd10203ff
  replied         KERN_SUCCESS - the target runs on

  before   p_flag 0x4004  P_TRACED=0   csflags 0x22000205
  after    p_flag 0x4004  P_TRACED=0   csflags 0x22000225

Narrate: it trapped, we read its registers, it is still running. P_TRACED never
moved, so the detect_debugger() that just caught lldb cannot see this. The only
csflags change is CS_INVALID_ALLOWED, and that came from the task port, not
from the breakpoint.

The pair is the point: same breakpoint, opposite outcome. The only difference
is which API the debugger used.
-->

---
clicks: 3
---

# esse bit muda debaixo de você

<div class="text-sm op-60 -mt-3 mb-4">quem escreve o <code>csflags</code> depois do <code>exec()</code></div>

<div class="csd">

| estado do processo              | `P_TRACED` | `csflags`    | o que entra / sai        |
| ------------------------------- | ---------- | ------------ | ------------------------ |
| intocado                        | `0`        | `0x22000205` | `VALID GET_TASK_ALLOW KILL SIGNED` |
| só `task_for_pid`               | `0`        | `0x22000225` | `+INVALID_ALLOWED`       |
| `hddb break` &nbsp;· brk + trap | `0`        | `0x22000225` | — nada muda              |
| `lldb` &nbsp;· ou só `ptrace`   | `1`        | `0x32000025` | `+DEBUGGED` `−KILL`      |

</div>

<div class="xnusrc">
  <code>./csflags &lt;pid&gt;</code> &nbsp;·&nbsp; mesmo pid, quatro momentos
  &nbsp;·&nbsp; nomes sem o prefixo <code>CS_</code>
</div>

<div v-click="1" class="mt-6 text-sm">
  <span class="op-60">o task port já custa </span><code>+CS_INVALID_ALLOWED</code>
  <span class="op-60"> — antes de ler um byte</span>
</div>

<div v-click="2" class="mt-3 text-sm ptracec">
  <code>+CS_DEBUGGED</code> <code>-CS_KILL</code>
  <span class="op-60"> são assinatura do </span><code>ptrace</code><span class="op-60">,
  não de "ter um debugger"</span>
</div>

<div v-click="3" class="mt-3 text-sm">
  <span class="op-60">e </span><code>CS_DEBUGGED</code>
  <span class="op-60"> não volta atrás — </span>
  <span class="text-[#00ff41]">is or HAS BEEN debugged</span>
</div>

<style>
.csd table {
  font-size: 0.6rem;
}
.csd th,
.csd td {
  padding: 0.35em 0.7em;
}
.csd td:first-child {
  opacity: 0.7;
}
.csd td:last-child {
  color: #00ff41;
  opacity: 0.85;
}
.csd tr:first-child td:last-child {
  color: inherit;
  opacity: 0.5;
}
.csd tbody tr:nth-child(3) td {
  color: #00ff41;
  opacity: 1;
  background: rgba(0, 255, 65, 0.06);
}
.csd tbody tr:last-child td {
  color: #e7c44d;
  opacity: 1;
  background: rgba(231, 196, 77, 0.07);
}
.csd tbody tr:last-child code,
.ptracec code {
  color: #e7c44d;
  border-color: rgba(231, 196, 77, 0.35);
  background: rgba(231, 196, 77, 0.08);
}
</style>

<!--
The debrief for the two clips. Rows 3 and 4 are what the audience just watched:
green is hddb, amber is lldb, the same colours as the clip frames.

It also qualifies "no fim das contas, é um bit" from earlier. "AMFI writes the
word at exec" is true; "and then it never changes" is not, and I only found this
because target started printing its own csflags.

THE TABLE IS ONE PID, FOUR MOMENTS. Run ./csflags against the same running
target between each step. Nothing is rebuilt or re-signed in between.

Row 2 is the one that surprises people: merely handing out the task control port
flips CS_INVALID_ALLOWED — before a single byte is read or written. I isolated
it with a tool that only calls task_for_pid and immediately deallocates. The
kernel is pre-authorising the port holder to invalidate pages, because that is
what a port holder is for.

Row 3 is our own debugger. It writes a brk, catches EXC_BREAKPOINT, restores,
and the target runs on — and the word is IDENTICAL to row 2. No CS_DEBUGGED.
CS_KILL still set.

Row 4 is lldb. And the important part: I reproduced that exact word with
ptrace(PT_ATTACHEXC) alone — no Mach exception ports, no task_for_pid, fifteen
lines of C. So it is ptrace that does this, not debugserver, and not "being
debugged" in the abstract.

CLICK 2 IS THE ONE TO DWELL ON. Look at which bit ptrace takes AWAY: CS_KILL,
"kill if it becomes invalid". A software breakpoint is a write into a signed
executable page, which invalidates it. The ptrace path asks the kernel for a
waiver up front. Our Mach path never asks — and is never killed either, which I
did not expect and cannot fully explain: the mach_vm_protect(VM_PROT_COPY) page
is presumably not what the check watches. Say that honestly if it comes up; I
did not chase it into xnu.

CLICK 3 — CS_DEBUGGED survives detach. Kill lldb, csflags stays 0x32000025. The
flag name is literal: "is or HAS BEEN debugged". A process carries it for life.

HONESTY: all of this is measured behaviour, not source-confirmed. I did not find
the xnu line that sets CS_DEBUGGED. If someone asks "where in the kernel?", the
correct answer is "I measured it from outside, I did not read that path".
-->

---

# pra não falar que eu não mencionei iOS

<div class="text-sm op-60 -mt-3 mb-5">mesmo protocolo, só que a trap acontece do outro lado do cabo</div>

<div class="ios">

<div class="ibox lldb">lldb &nbsp;<span class="op-50">· host, macOS</span></div>
<div class="iarrow">GDB Remote Serial Protocol</div>
<div class="ibox wire">usbmuxd &nbsp;<span class="op-50">· <code>/var/run/usbmuxd</code></span></div>
<div class="iarrow">USB &nbsp;ou&nbsp; WiFi</div>
<div class="ibox svc">lockdownd &nbsp;<span class="op-50">· autentica o pareamento</span></div>
<div class="iarrow"><code>com.apple.debugserver</code></div>
<div class="ibox svc">debugserver &nbsp;<span class="op-50">· roda no device</span></div>
<div class="iarrow"><code>task_for_pid()</code> &nbsp;·&nbsp; a mesma trap <span class="fsw2">-45</span></div>
<div class="ibox app">o app alvo</div>

</div>

<style>
.ios {
  margin-top: 0.2rem;
}
.ibox {
  text-align: center;
  font-size: 0.68rem;
  padding: 0.4em 0.6em;
  border: 1px solid;
  border-radius: 2px;
}
.ibox.lldb {
  border-color: #e7c44d;
  background: rgba(231, 196, 77, 0.08);
  color: #f3dd8f;
}
.ibox.wire {
  border-color: #6b7280;
  background: rgba(107, 114, 128, 0.1);
  color: #c9ccd1;
}
.ibox.svc {
  border-color: #3b82f6;
  background: rgba(59, 130, 246, 0.1);
  color: #b9d2ff;
}
.ibox.app {
  border-color: #6b7280;
  background: rgba(107, 114, 128, 0.06);
  color: #9aa0a6;
}
.iarrow {
  text-align: center;
  font-size: 0.56rem;
  opacity: 0.5;
  padding: 0.18em 0;
}
.iarrow::before {
  content: '↓';
  display: block;
  font-size: 0.85rem;
  line-height: 1;
}
.fsw2 {
  color: #00ff41;
}
</style>

<!--
The "sim, eu sei que iOS existe" slide. One minute, no demo.

The point: none of this talk was macOS-only. The protocol between lldb and
debugserver is the GDB Remote Serial Protocol either way. What changes on iOS is
only the TRANSPORT and the fact that you cannot just fork/exec debugserver
yourself — you have to ask lockdownd for it.

usbmuxd multiplexes TCP over the USB cable (socket lives at /var/run/usbmuxd on
the host). Over WiFi it is the same protocol without the multiplexer. lockdownd
is the device-side gatekeeper: it validates the pairing record and only then
starts the requested service by name.

Service names verified in libimobiledevice's debugserver.h:
    #define DEBUGSERVER_SERVICE_NAME "com.apple.debugserver"
    #define DEBUGSERVER_SECURE_SERVICE_NAME  ... ".DVTSecureSocketProxy"

And the punchline for the talk: once debugserver is running on the device, it
calls task_for_pid on the target app — the exact same trap -45, gated by the
exact same entitlement logic we spent the whole talk on. get-task-allow on the
app is what makes a development build debuggable. Same bit, different silicon.

Caveat: the service names come from libimobiledevice, not from Apple docs. Xcode
is not installed on this laptop so I could not confirm them in DVTFoundation.
-->

---
clicks: 2
---

# uns macetes aleatórios

<div class="text-sm op-60 -mt-3 mb-4">rodar código iOS nativo no Mac — e por que isso é essa talk inteira</div>

<div class="p0">

<div class="pbox">
  <code>posix_spawn</code> &nbsp;<span class="op-50">· <code>PLATFORM_IOS</code> + <code>START_SUSPENDED</code></span>
</div>
<div class="parrow">o processo nasce parado</div>
<div class="pbox mach">
  <code>task_for_pid</code> &nbsp;<span class="op-50">· <code>com.apple.security.cs.debugger</code> ou root</span>
</div>
<div class="parrow"><code>vm_protect</code> + <code>vm_write</code> &nbsp;·&nbsp; a mesma dupla do nosso <code>hddb</code></div>
<div class="pbox mach">
  patch em <code>_amfi_check_dyld_policy_self</code> &nbsp;<span class="op-50">· <code>return 0x5f</code></span>
</div>
<div class="parrow">agora o dyld aceita interpose</div>
<div class="pbox dyld">
  <code>DYLD_INTERPOSE</code> em <code>xpc_copy_entitlements_for_self</code>
</div>
<div class="parrow">devolve <code>com.apple.private.security.no-sandbox</code></div>
<div class="pbox done">
  <code>libsystem_secinit</code> desiste do sandbox &nbsp;<span class="op-50">· <code>SIGCONT</code></span>
</div>

</div>

<div v-click="1" class="mt-5 text-xs op-70 leading-relaxed">
  sem isso: <code>secinit</code> pede perfil pro <code>secinitd(8)</code>, que não
  reconhece o binário iOS, e o processo dá <code>abort(3)</code>
  <span class="text-[#00ff41]">antes da <code>main()</code></span>.
</div>

<div v-click="2" class="mt-3 text-xs op-70 leading-relaxed">
  <code>secinit</code> <span class="op-60">não é</span> hardened runtime: userspace
  antes da <code>main()</code>, decide <span class="text-[#00ff41]">sandbox</span> —
  enquanto <code>CS_RUNTIME</code> é kernel, no <code>exec()</code>. mesmo blob de
  entitlements, dois momentos.
</div>

<div class="mt-4 text-[0.6rem] op-45">
  Samuel Groß · Project Zero · 2021 —
  <span class="op-70">projectzero.google/2021/05/fuzzing-ios-code-on-macos-at-native.html</span>
</div>

<style>
.p0 {
  margin-top: 0.1rem;
}
.pbox {
  text-align: center;
  font-size: 0.62rem;
  padding: 0.4em 0.6em;
  border: 1px solid #6b7280;
  border-radius: 2px;
  background: rgba(107, 114, 128, 0.08);
  color: #c9ccd1;
}
.pbox.mach {
  border-color: #00ff41;
  background: rgba(0, 255, 65, 0.08);
  color: #b7ffc9;
}
.pbox.dyld {
  border: 1px dashed #9ca3af;
  background: rgba(156, 163, 175, 0.08);
  color: #d4d4d4;
}
.pbox.done {
  border-color: #d4d4d4;
  background: rgba(212, 212, 212, 0.06);
  color: #ffffff;
}
.parrow {
  text-align: center;
  font-size: 0.55rem;
  opacity: 0.55;
  padding: 0.18em 0;
}
.parrow::before {
  content: '↓';
  display: block;
  font-size: 0.8rem;
  line-height: 1;
}
</style>

<!--
The closing callback. Everything in this talk, used by someone else, for real
work. The coloured boxes are clips the audience already watched: task_for_pid
and vm_write are hddb's green path, DYLD_INTERPOSE is the grey first clip.

WHAT THEY WANTED: run iOS binaries natively on a Mac, so fuzzing runs at full
arm64 speed with no emulator. The CPU was never the problem - same instructions.
The problem is that macOS refuses to finish setting up an iOS process.

THE WALL: libsystem_secinit.dylib, a userspace library initializer that runs
before main(). Its logic: if the active platform is iOS and the entitlement
com.apple.private.security.no-sandbox is NOT present, set up the App Sandbox. It
asks secinitd(8) for a profile, secinitd cannot identify the app, and secinit
calls abort(3). Dead before main().

THE LOADER, step by step - and this is the slide:

  posix_spawn with PLATFORM_IOS and POSIX_SPAWN_START_SUSPENDED
  task_for_pid on the suspended child  <- needs com.apple.security.cs.debugger
                                          or root. OUR ENTITLEMENT SLIDE, exactly.
  vm_protect + vm_write to patch dyld's _amfi_check_dyld_policy_self so it just
  returns 0x5f, meaning "interposing is allowed"   <- OUR hddb, exactly: writing
                                          instructions into another process
                                          through a task port
  DYLD_INTERPOSE xpc_copy_entitlements_for_self to claim no-sandbox
                                       <- OUR FIRST DEMO, exactly
  SIGCONT

So the punchline to land: they did not find an exotic bug. They used
task_for_pid, they patched instructions in another process's memory, and they
swapped a symbol before main(). That is demos 1, 4 and 9 of this deck, composed
into a working iOS loader.

CLICK 2 - the distinction worth being precise about, because people conflate
these constantly. libsystem_secinit is userspace, before main(), and decides the
SANDBOX. Hardened runtime is CS_RUNTIME (0x10000), evaluated by AMFI in the
KERNEL at exec(). Different layers, different enforcement points. What they share
is the entitlements blob - read twice, at two different moments. That is the
symmetry the csflags slide already set up.

ONE MORE THING FROM THE ARTICLE, consistent with our own measurements: AMFI will
not accept a self-signed certificate for an iOS binary even with SIP off - it
wants an Apple signature or a valid provisioning profile. So this technique gets
the process running; it does not get you arbitrary signing.

VERIFIED: author, function names and the entitlement string were read off the
article, not from memory. It is Samuel Groß, not Ivan Fratric - docs/notes.txt had
that wrong for a while.
-->

---
layout: center
class: text-center
---

# então: que p***a é um debugger mesmo?

<div class="text-xl mt-8 op-85">
  um <span class="text-[#00ff41]">task port</span>, uma <span class="text-[#3b82f6]">trap</span> e uma mensagem Mach
</div>

<div class="text-sm mt-5 op-60">
  o <span class="text-[#e7c44d]">ptrace</span> é opcional — e é ele que acende o <code>P_TRACED</code>
</div>

<!--
The bookend. Same question as the third slide, now answerable in one line.
Pause on it before reading it out.

Green task port: hddb's path. Blue trap: the kernel deciding (-45, and the
csflags bit behind it). The Mach message: mach_vm_read, mach_vm_write and the
exception reply are all messages to a port.

Second line: lldb's way works too, but it is a choice, and it is the choice the
anti-debug looks for. The four points in docs/demo.txt, one more time if there is
time: task port + trap + message; one bit decides (with SIP on, root does not
help); a weaker flavor does not help, entitlements do; ptrace is optional.
-->

---
layout: center
class: text-center
---

# obrigado!

<div class="thanks">

<div class="tbox name">Igor Franca</div>

<div class="tbox typed">
  <span class="tw" style="--d: 0.4s">obrigado especial a <a href="https://instagram.com/mobseccrew" target="_blank">@mobseccrew</a></span>
  <span class="tw" style="--d: 1.7s">e a <a href="https://instagram.com/appleredteamvillage" target="_blank">@appleredteamvillage</a></span>
  <span class="tw end" style="--d: 3s">e a vocês por assistirem 🫶</span>
</div>

<div class="tbox link">
  <a href="https://github.com/Horaddrim" target="_blank">
    <carbon:logo-github /> &nbsp;github.com/Horaddrim
  </a>
</div>

<div class="tbox link">
  <a href="https://linkedin.com/in/igor.franca" target="_blank">
    <carbon:logo-linkedin /> &nbsp;linkedin.com/in/igor.franca
  </a>
</div>

</div>

<style>
.thanks {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.7rem;
  margin-top: 2rem;
}
.tbox {
  min-width: 24rem;
  padding: 0.55em 1.2em;
  border: 1px solid var(--matrix-green-faint);
  border-radius: 2px;
  font-size: 0.9rem;
}
.tbox.name {
  border-color: var(--matrix-green);
  color: var(--matrix-green);
  font-size: 1.1rem;
}
.tbox.typed {
  border-style: dashed;
  color: var(--matrix-green-mid);
  font-size: 0.82rem;
  padding: 1em 1.9em;
  line-height: 1.75;
  max-width: 94%;
}
.tbox.link a {
  border-bottom: none;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  font-size: 0.82rem;
}
/* Uma mascara por linha, escalonada pelo --d inline. Como desliza por
   porcentagem, nao depende do numero de caracteres — da pra editar o texto
   sem mexer no CSS. */
.tw {
  position: relative;
  display: block;
  width: fit-content;
  margin: 0 auto;
  white-space: nowrap;
}
.tw::after {
  content: '';
  position: absolute;
  top: 0.12em;
  bottom: 0.12em;
  left: 0;
  right: -2px;
  background: var(--matrix-bg);
  border-left: 2px solid transparent;
  animation: tw 1.2s steps(26, end) var(--d, 0.4s) forwards,
             twcur 0.6s step-end var(--d, 0.4s) 2;
}
.tw.end::after {
  animation: tw 1.2s steps(26, end) var(--d, 0.4s) forwards,
             twcur 0.6s step-end var(--d, 0.4s) infinite;
}
@keyframes tw {
  to {
    left: 100%;
  }
}
@keyframes twcur {
  0%,
  100% {
    border-left-color: var(--matrix-green);
  }
  50% {
    border-left-color: transparent;
  }
}
</style>

<!--
Fim. Deixa esse slide no ar durante o Q&A — os links ficam visíveis.
-->

---
layout: center
class: text-center
---

# backup

<!--
Not part of the talk. Pull these up in Q&A: the trap/syscall/MIG table that
used to open the deck, the old history slide, and the nine-row recap table.
-->

---

# só relembrando Mach traps vs syscalls

<div class="text-sm op-60 -mt-3 mb-5">mesma instrução, mesmo kernel — o que muda é o sinal no registrador <code>x16</code></div>

<div class="recap">

|               | Mach trap         | BSD syscall            | rotina MIG                  |
| ------------- | ----------------- | ---------------------- | --------------------------- |
| exemplo       | `task_for_pid()`  | `task_read_for_pid()`  | `mach_vm_read()`            |
| `x16`         | `-45`             | `539`                  | —                           |
| entrada       | `svc #0x80`       | `svc #0x80`            | `mach_msg()` → trap `-31`   |
| declarado em  | `mach_traps.h`    | `syscalls.master`      | `.defs` + `mig(1)`          |

</div>

<div class="xnusrc">
  <code>osfmk/mach/mach_traps.h</code> &nbsp;·&nbsp;
  <code>bsd/kern/syscalls.master</code> &nbsp;·&nbsp;
  <code>osfmk/mach/mach_vm.defs</code>
</div>

<div class="mt-7 text-xs op-70 leading-relaxed">
  <code>mach_vm.defs</code> &nbsp;·&nbsp; 627 linhas
  &nbsp;→&nbsp; <span class="text-[#00ff41]">11.058</span> linhas de C geradas
  &nbsp;<span class="op-60">(User.c + Server.c + header)</span>
</div>

<style>
.recap table {
  font-size: 0.72rem;
}
.recap th,
.recap td {
  padding: 0.4em 0.75em;
}
.recap td:first-child {
  opacity: 0.6;
}
</style>

<!--
Recap slide, sets up everything after it.

The punchline is that a Mach trap and a BSD syscall are the SAME instruction.
Verified live with lldb:

  task_for_pid          mov x16, #-0x2d    (-45)   svc #0x80
  task_read_for_pid     mov x16, #0x21b    (539)   svc #0x80
  task_inspect_for_pid  mov x16, #0x21a    (538)   svc #0x80

Identical svc. The kernel looks at the SIGN of x16: negative indexes the Mach
trap table, positive indexes the BSD syscall table. That is the entire
distinction people make such a fuss about.

MIG is a different animal — it is not a trap at all. A MIG routine is a message
send over a port. The generated client stub packs the arguments into a
mach_msg_header_t and calls mach_msg(), and mach_msg itself is what eventually
traps (mach_msg_trap is -31, mach_msg2_trap is -47).

The codegen number is the thing to dwell on. mig(1) ships at /usr/bin/mig
(bootstrap_cmds-138) and the .defs files are right there in the SDK:

  mig -user mach_vmUser.c -server mach_vmServer.c \
      -header mach_vm.h /path/to/mach/mach_vm.defs

  627 lines in  ->  5310 User.c + 4239 Server.c + 1509 header = 11058 lines out

Nobody hand-writes Mach IPC. That is why the signatures in the SDK headers look
the way they do — they are generated, not designed for humans. Good moment to
mention that this is also why the parameter names are so terse.
-->

---
layout: two-cols-header
layoutClass: gap-8
---

# por baixo dos panos

<div class="text-sm op-60 -mt-3 mb-4">o "encanamento" Mach + MIG que tudo depende, do Frida ao LLDB</div>

::left::

<v-clicks depth="2">

- **Darwin &lt; 9** · `task_for_pid()`, uid-gated <!-- <sup class="text-[#00ff41]">*</sup> -->
  - meio que era isso lol
- **Darwin 9 → 14** · MacOs Leopard adiciona um gate:
  - usa um daemon chamado `taskgated`
  - `task_for_pid-allow` · `com.apple.system-task-ports`
- **Darwin 15 → 19** · El Capitan liga o SIP por padrão
  - `CSR_ALLOW_TASK_FOR_PID` já no primeiro `csr.h`
- **Darwin 20** · Big Sur quebra as task port em portas dedicadas:
  - `control > read > inspect > name`
  - syscalls novas (`538`/`539`) ao lado da trap `-45`, que continua lá
- **Darwin 21 → ??** · Monterey "granularizou" mais ainda:
  - `…system-task-ports.control` · `.read`
  - `.name.safe` · `.token.read`

</v-clicks>

::right::

```c {1-4|6-13}
/* mach_traps.h — filed under "Obsolete interfaces." */
kern_return_t task_for_pid(
    mach_port_name_t target_tport,
    int pid, mach_port_name_t *t);

/* syscalls.master — 538 / 539, no public header */
int task_inspect_for_pid(
    mach_port_name_t target_tport,
    int pid, mach_port_name_t *t);

int task_read_for_pid(
    mach_port_name_t target_tport,
    int pid, mach_port_name_t *t);
```

<div class="xnusrc">
  <code>osfmk/mach/mach_traps.h</code> &nbsp;·&nbsp;
  <code>bsd/kern/syscalls.master</code>
</div>

<!-- <div class="abs-bl m-6 text-xs op-50">
  <span class="text-[#00ff41]">*</span> também existiam outras Mach APIs como a processor_set_tasks()
</div> -->

<style>
/* Scoped to the ul, not .col-left: .col-left is the layout component's
   element and never receives this slide's scope id. */
.col-left ul {
  font-size: 0.78rem;
  line-height: 1.45;
}
.col-left ul > li {
  margin: 0.26em 0;
}
.col-left ul ul > li {
  margin: 0.12em 0;
  font-size: 0.95em;
  opacity: 0.9;
}
</style>

---
clicks: 1
---

# então, recapitulando: quem barrou a gente

<div class="text-sm op-60 -mt-3 mb-3">o objetivo foi sempre o mesmo — ler e escrever na memória de outro processo</div>

<div class="recap">

| tentativa                       | alvo               | resultado                        | quem barrou              |
| ------------------------------- | ------------------ | -------------------------------- | ------------------------ |
| `DYLD_INTERPOSE`                | `target`           | hook roda antes da `main()`       | <span class="ok">—</span> nem passa pelo kernel |
| `DYLD_INTERPOSE`                | `target-hardened`  | access denied                    | `CS_FORCED_LV`           |
| `task_for_pid`                  | `target`           | `kr = 0` · read + write          | <span class="ok">—</span> `get-task-allow` |
| `task_for_pid`                  | `target-hardened`  | `kr = 5`                         | AMFI · sem entitlement   |
| `task_read` / `inspect_for_pid` | `target-hardened`  | `EPERM` · só `name` sobrevive    | AMFI · a flavor não salva |
| `task_for_pid`                  | `launchd`          | `kr = 5`                         | AMFI · platform binary   |
| `lldb`                          | `target-hardened`  | attach failed                    | `CS_RUNTIME`             |
| patch no CodeDirectory          | cópia do hardened  | `lldb` e `DYLD_INSERT` voltam    | o `0x4` continua ausente |
| `hddb break`                    | `target`           | `brk #0` · `P_TRACED = 0`        | <span class="ok">—</span> |

</div>

<div v-click="1" class="mt-5 text-sm">
  <span class="op-60">sobrou uma linha sem bloqueio nenhum — e é ela que vira o
  </span><span class="text-[#00ff41]">nosso debugger</span>
</div>

<style>
.recap table {
  font-size: 0.58rem;
}
.recap th,
.recap td {
  padding: 0.3em 0.7em;
}
.recap td:first-child,
.recap td:nth-child(2) {
  opacity: 0.8;
}
.recap tbody tr:last-child td {
  color: #00ff41;
  opacity: 1;
}
.recap .ok {
  color: #00ff41;
  padding-right: 0.3em;
}
.recap code {
  padding: 0.05em 0.3em;
}
</style>

<!--
The recap. Everything before this slide was one attempt after another at the
same goal; this is the scoreboard, and it exists so the last row lands.

Read it as three groups, not nine rows:

  1. The two DYLD_INTERPOSE rows. Nothing to do with the kernel — the hook is
     installed before main() runs. It works on target and dies on
     target-hardened, and what kills it is CS_FORCED_LV, NOT CS_RESTRICT. That
     correction matters: I said the opposite earlier in the lab, and section 11
     of the notes has the retraction. Library validation refuses the insert.

  2. The four task port rows. Same trap, three targets, and the flavor does not
     save you: control, read and inspect all fail identically against a hardened
     target. task_name_for_pid survives, and a name port gives you neither read
     nor write, so surviving is worthless. vmmap wins on entitlements alone. All
     four flavors re-measured with SIP on — identical, cell for cell.

  3. lldb and the CodeDirectory patch. lldb is refused on target-hardened
     because CS_RUNTIME is actually enforced now. Clearing that one bit in a
     COPY of the binary brings lldb and dyld insertion back and still passes
     codesign --verify — but task_for_pid still returns 0x5, because the
     entitlement gate is a separate gate. Two locks, two keys. Adhoc signing
     only; say so before someone asks.

Then the last row, which is where we are going: our own tool, on a process we
are allowed to touch, doing the one thing lldb cannot do without announcing
itself — a breakpoint with P_TRACED still zero. Nothing in the "quem barrou"
column, because there is nothing left to block.

Every number here is with SIP ON. If asked: yes, I re-ran the whole list after
csrutil enable, and the notes say which rows moved.

Next: our own debugger. The mechanism, then lldb and hddb back to back, then
the debrief table.
-->

---

# SIP completo: as cinco medições

<div class="text-sm op-60 -mt-3 mb-4">a versão longa do slide do SIP — <code>results/</code> e <code>docs/sip_research.md</code></div>

<div class="sipt">

| medição                                       | SIP on                              | só `--without debug`                | SIP off                             |
| --------------------------------------------- | ----------------------------------- | ----------------------------------- | ----------------------------------- |
| `task_for_pid` · usuário → hardened, `launchd` | <span class="no">recusa</span>      | <span class="no">recusa</span>      | <span class="no">recusa</span>      |
| `task_for_pid` · **root** → hardened, `launchd` | <span class="no">recusa</span>      | <span class="yes">todas as portas</span> | <span class="yes">todas as portas</span> |
| `csflags` · `target-hardened`                  | `0x22011311`                        | `0x22011311`                        | `0x22010001`                        |
| `DYLD_INSERT` → `target-hardened`              | <span class="no">access denied</span> | <span class="no">access denied</span> | <span class="yes">hook roda</span> |
| `lldb` (usuário) → `target-hardened`           | <span class="no">attach failed</span> | <span class="yes">anexa</span>      | <span class="yes">anexa</span>      |

</div>

<div class="text-xs op-55 mt-4 leading-relaxed">
  nomes sem o prefixo <code>CS_</code> &nbsp;·&nbsp; SIP off tira <code>FORCED_LV HARD KILL ENFORCEMENT</code> no <code>exec()</code>
  &nbsp;·&nbsp; <code>launchd</code>: <code>0x26015b11</code> → <code>0x26014a01</code> sem SIP
</div>

<style>
.sipt table {
  font-size: 0.6rem;
}
.sipt th,
.sipt td {
  padding: 0.35em 0.6em;
}
.sipt td:first-child {
  opacity: 0.75;
}
.sipt .no {
  color: #3b82f6;
}
.sipt .yes {
  color: #00ff41;
  opacity: 0.85;
}
</style>

<!--
Backup for the SIP slide: the same three configurations with the csflags and
dyld rows that the main slide folds into its footer. Every cell is in
results/sip-{on,custom,off}-{user,root}.txt; docs/sip_research.md has the
four-target version and the reasoning.

The point of rows 3 and 4: --without debug does NOT touch csflags, so the dyld
block stays. The exec-time loosening comes from another switch that a full
disable also relaxes.
-->

---

# o funil não é todo XPC

<div class="text-sm op-60 -mt-3 mb-4">o mesmo hook do primeiro clip, cinco caminhos de XPC — <code>./xpc_paths.sh</code> → <code>results/xpc-paths.txt</code></div>

<div class="xpct">

| caminho                                    | resposta | hook (interpose)                              | breakpoint (`lldb`)                     |
| ------------------------------------------ | -------- | --------------------------------------------- | --------------------------------------- |
| `getpwnam("root")` → libinfo → opendirectoryd | ok       | <span class="yes">vê pedido e resposta</span> | <span class="lldb">1</span>             |
| `xpc_connection` → `cfprefsd`              | ok       | <span class="no">quieto</span>                | 0                                       |
| `xpc_connection`, listener anônimo         | ok       | <span class="no">quieto</span>                | 0                                       |
| `NSXPCConnection`, listener anônimo        | ok       | <span class="no">quieto</span>                | 0                                       |
| `CFPreferencesCopyAppValue`                | ok       | <span class="yes">só o `getpwuid` do home</span> | <span class="lldb">1</span>             |

</div>

<div class="text-xs op-55 mt-4 leading-relaxed">
  hook e breakpoint batem em toda linha &nbsp;·&nbsp; só as buscas de usuário da libinfo passam no funil &nbsp;·&nbsp;
  a preferência em si vai pro <code>cfprefsd</code> por <code>xpc_connection</code>, invisível &nbsp;·&nbsp; <code>./xpc_paths.sh --lldb</code>
</div>

<style>
.xpct table {
  font-size: 0.65rem;
}
.xpct th,
.xpct td {
  padding: 0.35em 0.6em;
}
.xpct td:first-child {
  opacity: 0.75;
}
.xpct .no {
  color: #3b82f6;
}
.xpct .yes {
  color: #00ff41;
}
.xpct .lldb {
  color: #e7c44d;
}
</style>

<!--
Only if someone asks "does that hook see all XPC?" after the opening clip.

Answer: no. xpc_paths.m makes one round trip per path and checks the reply came
back. Two counters on xpc_pipe_routine: the opening clip's hook (xpc_spy.dylib)
and an lldb breakpoint (amber), which sees every call, interposable or not.
They agree on every row:
  - getpwnam: 1. The libinfo lookup from the opening clip.
  - xpc_connection, NSXPCConnection: 0 in both. They never use this funnel,
    not even from inside libxpc.
  - CFPreferences: 1 in both, but it is NOT the preference. It is a getpwuid
    from CoreFoundation finding the home directory. The value itself goes to
    cfprefsd over xpc_connection, unseen.

So the funnel is libinfo's user lookups, not the process's XPC.

If asked about reproducing it: xpc_paths.sh pins __CF_USER_TEXT_ENCODING,
because CoreFoundation otherwise does its own getpwuid at load and libinfo's
cache then swallows the CFPreferences one. That cache fooled the first
write-up into "a call the hook cannot see" - docs/notes.txt section 25 has the
story and the full write-up.
-->
