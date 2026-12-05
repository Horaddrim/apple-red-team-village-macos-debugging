# Demo 9 — o nosso debugger: `brk #0` sem `ptrace`

> `./demo.sh` → **9** · ou `./breakpoint_demo.sh`

## O que mostra

O `hddb` coloca um breakpoint em `check_passphrase` num processo vivo, pega a
exceção, lê os registradores e deixa o processo seguir — **sem `ptrace`**. O
`P_TRACED` nunca acende, então o `detect_debugger()` da [demo 3](03-detect-debugger.md)
não consegue ver.

## Como rodar

Use um alvo **recém-iniciado** (tecla **t** no `demo.sh`), senão o antes/depois
do `csflags` não aparece:

```sh
./breakpoint_demo.sh                              # target / check_passphrase
./breakpoint_demo.sh "" target detect_debugger    # outro símbolo (vai dar timeout: só roda no início)
./breakpoint_demo.sh "" target-hardened           # falha no task_for_pid, de propósito
```

## O que você deve ver

```text
--- before ---
  p_flag          0x4004   P_TRACED=0
  pid 20724  csflags = 0x22000205

breakpoint
  exception port  0x1e03  (EXC_MASK_BREAKPOINT, no ptrace)
  saved           0xd10203ff
  wrote           0xd4200000  (brk #0)
  waiting for the target to run into it...

*** trapped ***
  exception       6  (EXC_BREAKPOINT)
  pc              0x10013c7ec
  x0              0x16fcc3669
  lr              0x10013ca30
  restored        0xd10203ff
  replied         KERN_SUCCESS - the target runs on

--- after ---
  p_flag          0x4004   P_TRACED=0
  pid 20724  csflags = 0x22000225
```

## Como funciona

1. `task_for_pid` → task port do alvo (precisa de `CS_GET_TASK_ALLOW`).
2. `task_set_exception_ports(EXC_MASK_BREAKPOINT)` → as exceções de breakpoint
   do alvo viram mensagens Mach para uma porta nossa.
3. Salva a primeira instrução de `check_passphrase` e escreve `brk #0`
   (`0xd4200000`) por cima. O `target` em modo `hold` chama essa função a cada 2s,
   então ele mesmo cai no breakpoint.
4. A exceção chega como mensagem Mach (o servidor gerado pelo `mig` a partir do
   `mach_exc.defs` do SDK; veja `build.sh`). Lemos o estado da thread, restauramos
   a instrução original e respondemos `KERN_SUCCESS` — o alvo continua.

## Compare com a demo 3

| | lldb (demo 3) | hddb (demo 9) |
|---|---|---|
| `P_TRACED` | 1 | 0 |
| `CS_DEBUGGED` | aparece | não aparece |
| `CS_KILL` | some | continua |
| `CS_INVALID_ALLOWED` | aparece | aparece (efeito do task port) |

Debugger não precisa ser `ptrace`. O `ptrace` é uma escolha — e é exatamente ela
que acende o bit que o anti-debug procura.

## Arquivos

`breakpoint_demo.sh` · `src/hddb.c` (`hddb break`) · `gen/` (gerado pelo `mig` no build)
