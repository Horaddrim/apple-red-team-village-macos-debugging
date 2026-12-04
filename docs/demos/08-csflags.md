# Demo 8 — no fim das contas, é um bit

> `./demo.sh` → **8** · ou `./csflags <pid>`

## O que mostra

Tudo o que as demos anteriores mostraram cabe numa palavra de 32 bits: o
`csflags` que o AMFI escreve no processo no `exec()`. `./csflags` lê essa palavra
de qualquer pid (via `csops`) e decodifica bit a bit.

## Como rodar

```sh
./csflags $(pgrep -n -x target)
./csflags $(pgrep -n -x target-hardened)
./csflags 1                                  # launchd
```

## O que você deve ver

```text
pid 20526  csflags = 0x22000205        (target, recém-iniciado)
  0x00000001  CS_VALID
  0x00000004  CS_GET_TASK_ALLOW          task_for_pid is permitted
  0x00000200  CS_KILL
  0x02000000  CS_NO_UNTRUSTED_HELPERS
  0x20000000  CS_SIGNED

pid 20528  csflags = 0x22011311        (target-hardened)
  0x00000001  CS_VALID
  0x00000010  CS_FORCED_LV               library validation forced on
  0x00000100  CS_HARD
  0x00000200  CS_KILL
  0x00001000  CS_ENFORCEMENT
  0x00010000  CS_RUNTIME                 hardened runtime policies
  0x02000000  CS_NO_UNTRUSTED_HELPERS
  0x20000000  CS_SIGNED

pid 1  csflags = 0x26015b11            (launchd)
  ... + CS_RESTRICT, CS_ENTITLEMENTS_VALIDATED, CS_PLATFORM_BINARY
```

Se o `target` mostrar `0x22000225`, alguém já pegou o task port dele
(`CS_INVALID_ALLOWED`, 0x20, fica ligado até o processo morrer). Reinicie os
alvos (tecla **t** no `demo.sh`).

## Como ler

| bit | nome | o que decide aqui |
|---|---|---|
| `0x4` | `CS_GET_TASK_ALLOW` | o kernel entrega o task port (demos 4 e 9 funcionam) |
| `0x10000` | `CS_RUNTIME` | hardened runtime: sem `get-task-allow`, sem task port (demo 5) |
| `0x10` | `CS_FORCED_LV` | dylib inserida tem que ser da Apple ou do mesmo time (demo 1 falha) |
| `0x10000000` | `CS_DEBUGGED` | aparece quando o `ptrace` entra (demo 3), não com o hddb (demo 9) |

O mesmo binário, assinado de dois jeitos, vira duas palavras diferentes — e é
isso que o kernel consulta.

## Arquivos

`src/csflags.c` · `src/flags.h` (a tabela de bits, conferida com o `cs_blobs.h`)
