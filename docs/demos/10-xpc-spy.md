# Demo 10 — `DYLD_INTERPOSE` no `xpc_pipe_routine`

> `./demo.sh` → **10** (via **s** a partir da 9) · ou `./xpc_spy_demo.sh` · é o clip que abre a talk

## O que mostra

O mesmo truque da [demo 1](01-interpose.md), apontado para uma função de verdade
do sistema: `xpc_pipe_routine`, da libxpc. Com o hook, um simples
`getpwnam("root")` mostra o pedido XPC que a libinfo manda para o
`opendirectoryd` e a resposta inteira.

## Como rodar

```sh
./xpc_spy_demo.sh
# ou passo a passo:
dyld_info -exports /usr/lib/system/libxpc.dylib | grep _xpc_pipe_routine
DYLD_INSERT_LIBRARIES=./xpc_spy.dylib ./xpc_probe root
DYLD_INSERT_LIBRARIES=./xpc_spy.dylib ./xpc_probe --connection   # o hook fica quieto
```

## O que você deve ver

```text
xpc >> <dictionary: ...> { count = 3, ...
	"rpc_version" => <int64: ...>: 2
	"name" => <string: ...> { ... contents = "root" }
	"rpc_name" => <string: ...> { ... contents = "getpwnam" }
}
xpc << <dictionary: ...> { count = 9, ...
	"pw_dir" => ... "/var/root"
	"pw_name" => ... "root"
	"pw_shell" => ... "/bin/sh"
	...
}
root -> uid=0 gid=0 dir=/var/root shell=/bin/sh
```

`root` de propósito: a resposta é igual em qualquer Mac e não expõe dado pessoal.

## Por que funciona

- `_xpc_pipe_routine` é exportado pela libxpc (aparece no `dyld_info` e no
  `libxpc.tbd` do SDK), mas **nenhum header declara**. A assinatura vem do código
  aberto da própria Apple — o `ds_module.c` da Libinfo chama
  `rc = xpc_pipe_routine(od_pipe, payload, &reply)`:
  `int (xpc_pipe_t, xpc_object_t, xpc_object_t *)`.
- `src/xpc_spy.c` declara só isso, imprime o pedido, chama a original e imprime a
  resposta. Mesmo mecanismo da demo 1: sem task port, sem kernel.

## O que ele **não** vê

Não é "todo o XPC do processo". `./xpc_paths.sh` mede cinco caminhos com o hook
e, com `--lldb`, com um breakpoint (que vê qualquer chamada):

| caminho | hook | lldb | o que passou pelo `xpc_pipe_routine` |
|---|---|---|---|
| `getpwnam` via libinfo | 1 | 1 | `getpwnam` |
| `xpc_connection` → `cfprefsd` | 0 | 0 | — |
| `xpc_connection`, listener anônimo | 0 | 0 | — |
| `NSXPCConnection`, listener anônimo | 0 | 0 | — |
| `CFPreferencesCopyAppValue` | 1 | 1 | `getpwuid` (o CF buscando o home) |

Só as buscas de usuário da libinfo passam por esse funil. A preferência em si vai
para o `cfprefsd` por `xpc_connection`, e o hook não vê.

`--lldb` precisa rodar num terminal de verdade (o lldb pede autorização). O
script fixa `__CF_USER_TEXT_ENCODING` com o seu uid: sem isso o CoreFoundation
faz um `getpwuid` próprio ao carregar, o cache da libinfo responde o do
CFPreferences, e o resultado muda de um shell para outro. A história completa
está em `docs/notes.txt`, seção 25.

## Arquivos

`src/xpc_spy.c` · `src/xpc_probe.c` · `src/xpc_paths.m` · `xpc_spy_demo.sh` ·
`xpc_paths.sh` · `results/xpc-paths.txt`
