# Demo 7 — `task_for_pid` passo a passo, até a trap -45

> `./demo.sh` → **7** · ou `./lldb_trap_demo.sh "" target` e `./lldb_trap_demo.sh`

## O que mostra

O `hddb` rodando dentro do lldb, parado no stub `task_for_pid` da libSystem.
Duas instruções levam para o kernel; o valor de volta em `x0` é o veredito:
`0` contra o `target`, `5` contra o `target-hardened`.

## Como rodar

```sh
./lldb_trap_demo.sh "" target     # contra o target normal
./lldb_trap_demo.sh               # contra o target-hardened (padrão)
```

No breakpoint, nas duas vezes:

```text
si                  mov x16, #-0x2d     (-45: o número da trap)
si                  svc #0x80           (aqui é a troca de contexto pro kernel)
finish              volta pro acquire_task do hddb
register read x0    0x0 = KERN_SUCCESS, 0x5 = KERN_FAILURE
```

O lldb pode pedir senha de administrador (Developer Mode desligado).

## Por que importa

- `task_for_pid` não é uma syscall BSD: é uma **Mach trap**. No ARM64 o número
  vai em `x16` — negativo para Mach traps (-45), positivo para syscalls BSD.
  `svc #0x80` entra no kernel.
- O kernel decide naquela única instrução; tudo o que vem antes é o stub da
  libSystem. A decisão em si usa o `csflags` do alvo — [demo 8](08-csflags.md).
- As variantes de leitura/inspeção (`task_read_for_pid`, `task_inspect_for_pid`)
  são syscalls BSD (539 e 538), não traps — e com o alvo hardened falham igual
  (`./tfp <pid>`).

## Arquivos

`lldb_trap_demo.sh` · `src/hddb.c` (`acquire_task`)
