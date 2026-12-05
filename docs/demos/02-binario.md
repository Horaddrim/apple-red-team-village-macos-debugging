# Demo 2 — o que dá pra ver no binário parado

> `./demo.sh` → **2** · ou `./native_target_functions.sh` / `./disarm_target_functions.sh`

## O que mostra

Antes de olhar para um processo vivo: o binário em disco já entrega as funções, o
código delas e onde a senha (codificada) mora. Tudo isso é análise estática — nada
de task port, nada de kernel.

## Como rodar

```sh
./native_target_functions.sh                    # lista funções (nm + otool)
./native_target_functions.sh detect_debugger    # desmonta uma função
./disarm_target_functions.sh                    # o mesmo com o disarm
./disarm_target_functions.sh detect_debugger
```

O `disarm` não vem no repo: é uma ferramenta de terceiros que fica em
`tools/disarm` (ignorado pelo git). Sem ela, use só as ferramentas nativas — o
script do disarm avisa e sai. Também dá pra apontar outro caminho com
`DISARM=/caminho/pro/disarm`.

## O que você deve ver

```text
--- functions in target (nm) ---
0000000100000000 T __mh_execute_header
0000000100000500 T _detect_debugger
00000001000007ec T _check_passphrase
0000000100000920 T _main
```

## Por que importa

- `kEncodedSecret` é um `static const` — vai para `__TEXT,__const`. O offset dessa
  seção no arquivo (`otool -l target`) é a metade estática do endereço que a
  [demo 4](04-reveal-password.md) lê da memória; a outra metade é a base do
  `__TEXT` no processo vivo (ASLR).
- A senha não está em claro: é XOR com a chave `azeroth`. A demo 4 mostra os
  bytes crus e depois decodifica.

## Arquivos

`native_target_functions.sh` · `disarm_target_functions.sh` · `src/target.c`
