# Demo 4 — lendo a senha da memória de um processo vivo

> `./demo.sh` → **4** · ou `./reveal_password.sh`

## O que mostra

O `hddb` (o nosso debugger) pega o task port do `target` com `task_for_pid`, lê
40 bytes da memória dele com `mach_vm_read` e o script decodifica a senha. O
processo continua rodando e não percebe nada.

## Como rodar

```sh
./target amindneedsbookslikeaswordneedsawhetstone hold &   # o demo.sh sobe isso sozinho
./reveal_password.sh     # mostra o comando, espera uma tecla, executa
```

## O que você deve ver

```text
--- static ---
  binary          target
  __const offset  0x1577
--- live ---
  pid             20526
  __TEXT base     0x102ebc000
  computed addr   0x102ebd577

--- command ---
  ./hddb read 20526 0x102ebd577 40

read 40 bytes from pid 20526 @ 0x102ebd577
00 17 0c 1c 0b 1a 0d 04 1e 16 10 00 1b 03 12 16 0c 19 0a 15 ...

--- xor with "azeroth" ---
  amindneedsbookslikeaswordneedsawhetstone
```

O pid e os endereços mudam a cada execução (ASLR); o script recalcula sempre.

## Por que funciona

- **Endereço:** offset estático de `__TEXT,__const` no arquivo (`otool -l`) +
  base do `__TEXT` no processo vivo (`vmmap`). A [demo 2](02-binario.md) mostra a
  metade estática.
- **Permissão:** o `target` é assinado com o entitlement
  `com.apple.security.get-task-allow` (`src/get-task-allow.plist`), que vira o bit
  `CS_GET_TASK_ALLOW` (0x4). É esse bit que faz o kernel/AMFI entregar o task port
  para um processo comum do mesmo usuário.
- **Leitura:** com o task port, `mach_vm_read` copia a memória. Sem `ptrace`, sem
  parar o processo — `P_TRACED` continua 0.

## Efeito colateral

Pegar o task port deixa `CS_INVALID_ALLOWED` (0x20) ligado no alvo até ele
morrer. Por isso as demos que comparam `csflags` antes/depois pedem um alvo novo
(tecla **t** no `demo.sh`).

## Arquivos

`reveal_password.sh` · `src/hddb.c` (`hddb read`) · `src/get-task-allow.plist`
