# Demo 5 — o mesmo comando, alvo hardened

> `./demo.sh` → **5** · ou `./reveal_password.sh "" target-hardened`

## O que mostra

O mesmo `hddb read`, contra uma cópia do mesmo binário assinada com hardened
runtime e **sem** `get-task-allow`. O kernel recusa o task port.

## Como rodar

```sh
./target-hardened amindneedsbookslikeaswordneedsawhetstone hold &
./reveal_password.sh "" target-hardened
```

## O que você deve ver

```text
--- command ---
  ./hddb read 20528 0x102b21577 40

task_for_pid(20528): (os/kern) failure (0x5)
```

## Por que acontece

- `target-hardened` é um `cp` do `target`, re-assinado com `codesign -o runtime`
  e sem entitlements (veja `build.sh`). O código é idêntico; só a assinatura muda.
- Sem `CS_GET_TASK_ALLOW`, o `task_for_pid` volta `KERN_FAILURE` (5). Pedir um
  flavor menor também não ajuda — `./tfp <pid>` testa os quatro:

```text
pid     process           csflags     platform  runtime  gta   control   read    inspect  name
20528   target-hardened   0x22011311  -         yes      -     kr=5     EPERM  EPERM   ok
```

  Só a porta `name` (que não dá acesso a nada) é entregue.
- Rodar como root com o SIP ligado não muda isso. O que muda, e quando, está
  medido em `results/` e em [`docs/sip_research.md`](../sip_research.md)
  (`./sip_matrix.sh`).

## Arquivos

`reveal_password.sh` · `src/tfp.c` · `build.sh`
