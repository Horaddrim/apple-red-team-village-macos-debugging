# Demo 3 — `detect_debugger`: o anti-debug pegando o lldb

> `./demo.sh` → **3** · ou `./lldb_demo.sh`

## O que mostra

O `target` checa, logo no começo da `main()`, se está sendo debugado. Rodando
normal, passa. Rodando dentro do `lldb`, ele se vê (`P_TRACED=1`), imprime
`debugger detected` e sai com status 3.

## Como rodar

```sh
./target amindneedsbookslikeaswordneedsawhetstone   # sem debugger: passa
./lldb_demo.sh                                      # no lldb: digite continue, depois quit
```

O lldb pode pedir sua senha de administrador na primeira vez (com o Developer
Mode desligado, o macOS pede autorização para debugar).

## O que você deve ver

O script para no breakpoint em `detect_debugger`. Depois do `continue`:

```text
p_flag=0x00005806  P_TRACED=1  p_debugger=0
  0x00000002  P_CONTROLT                 has a controlling terminal
  0x00000004  P_LP64                     process is LP64
  0x00000800  P_TRACED                   debugged process being traced
  0x00001000  P_DISABLE_ASLR             ASLR disabled for this process
  0x00004000  P_EXEC                     process called exec
csflags=0x32000025
  0x00000001  CS_VALID                   signature currently valid
  0x00000004  CS_GET_TASK_ALLOW          task_for_pid is permitted
  0x00000020  CS_INVALID_ALLOWED         may run with invalid pages
  0x02000000  CS_NO_UNTRUSTED_HELPERS    no non-platform dyld or Rosetta
  0x10000000  CS_DEBUGGED                is or has been debugged
  0x20000000  CS_SIGNED                  has a signature
debugger detected
Process 3344 exited with status = 3 (0x00000003)
```

## Por que funciona

- `detect_debugger()` pede ao kernel a `kinfo_proc` do próprio processo via
  `sysctl` e olha o bit `P_TRACED` do `p_flag`. O lldb usa `ptrace`, e é o `ptrace`
  que acende esse bit.
- `p_debugger` continua 0 — é um campo que não indica nada útil aqui. Anti-debug
  que olha para ele é enganado.
- Compare o `csflags` com a execução normal (`0x22000205`, na [demo 1](01-interpose.md)):
  com o lldb aparecem `CS_DEBUGGED` e `CS_INVALID_ALLOWED`, e o `CS_KILL` some.
  Isso também é efeito do `ptrace`.
- `P_CONTROLT` (0x2) só aparece porque o processo tem um terminal. Com a saída
  redirecionada, o `p_flag` vira `0x00005804`. É a mesma demo.

A [demo 9](09-hddb.md) para o mesmo processo num breakpoint **sem** `ptrace` — e
aí nenhum desses bits muda.

## Arquivos

`lldb_demo.sh` · `src/target.c` (`detect_debugger`) · `src/proc_flags.h`
