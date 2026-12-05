# Demo 1 — `DYLD_INTERPOSE`: trocar a função sem tocar no kernel

> `./demo.sh` → **1** · ou `./interpose_demo.sh`

## O que mostra

O mesmo binário, com a mesma senha errada, diz `access denied` sem o hook e
`access granted` com ele. Ninguém pediu permissão ao kernel, nenhum task port foi
aberto, e o processo nem sabe que foi mexido (`P_TRACED=0` nas duas execuções).

## Como rodar

```sh
./build.sh            # uma vez
./interpose_demo.sh   # ou: ./interpose_demo.sh <senha>
```

## O que você deve ver

```text
--- without interpose ---
p_flag=0x00004004  P_TRACED=0  p_debugger=0
...
access denied
exit=1
--- with interpose ---
p_flag=0x00004004  P_TRACED=0  p_debugger=0
...
hello
access granted
exit=0
```

## Por que funciona

- `src/interpose.c` tem uma seção `__DATA,__interpose`: uma tabela de pares
  "substituta → original". Quando o `dyld` carrega a dylib (via
  `DYLD_INSERT_LIBRARIES`), ele reescreve toda chamada a `check_passphrase` que
  cruza uma fronteira de imagem para cair em `fake_check_passphrase`, que imprime
  `hello` e devolve 1.
- Isso acontece **antes da `main()`**, dentro do próprio processo. Não existe
  debugger aqui: é o loader fazendo o trabalho dele.
- O `target` é linkado com `-Wl,-interposable` (veja `build.sh`). Sem essa flag,
  a chamada a `check_passphrase` vira um branch direto dentro do binário e o hook
  é ignorado em silêncio — interpose só pega chamada que passa pela tabela de
  símbolos.

## Onde para de funcionar

No `target-hardened` (hardened runtime, `CS_FORCED_LV`) a dylib inserida é
recusada: library validation exige que ela seja assinada pela Apple ou pelo mesmo
time. Isso é o que a [demo 8](08-csflags.md) mostra em bits, e o que o
`./sip_matrix.sh` mede com o SIP ligado e desligado.

## Arquivos

`src/interpose.c` · `src/target.c` · `interpose_demo.sh`
