# Debugging MacOS

Honestamente já virou uma coleção de notas e alguns testes, mas primariamente esse repo
tem os slides e o código de tudo que mostrei na talk "Debugging MacOS 101" na Apple Red Team Village no Mind The Sec 2026.

Toda afirmação feita no palco tem um experimento aqui que você pode clonar e rodar
no seu Mac. Os resultados medidos estão em [`results/`](results/).

- [Requisitos](#requisitos)
- [Rodando as demos](#rodando-as-demos)
- [As demos, uma por uma](#as-demos-uma-por-uma)
- [Experimentos](#experimentos)
- [Rodando os slides localmente](#rodando-os-slides-localmente)
- [Estrutura do repo](#estrutura-do-repo)

## Requisitos

- **Mac com Apple Silicon (arm64).** O `hddb` usa estado de thread ARM64 e `brk #0`.
- **Xcode Command Line Tools** (`xcode-select --install`): `clang`, `mig`, `codesign`, `otool`, `lldb`.
- **SIP ligado.** Tudo foi medido assim (macOS 26.7.3, 25G342). Não precisa desligar nada
  para rodar as demos.
- Opcionais:
  - [Deno](https://deno.com) 2.x, para os slides.
  - [asciinema](https://asciinema.org) (`brew install asciinema`), só para regravar os clips.
  - `disarm`, ferramenta de terceiros usada na demo 2. Não vem no repo: coloque o binário
    em `tools/disarm` (ignorado pelo git) ou aponte com `DISARM=/caminho/pro/disarm`.

Rode tudo **a partir da raiz do repo**.

## Rodando as demos

```sh
git clone <este repo> labs && cd labs
./build.sh      # compila e assina tudo; uma vez só
./demo.sh       # menu com todas as demos
```

`build.sh` é o único script que compila ou assina alguma coisa. Os outros só
conferem se o binário existe e mandam você rodar o `build.sh` se não existir.

### O menu (`./demo.sh`)

| tecla | o que faz |
|---|---|
| `s` ou Enter | roda a próxima demo |
| `1`–`9` | pula para a demo com esse número |
| `t` | (re)inicia os alvos `target` e `target-hardened` |
| `b` | roda o `build.sh` |
| `q` | sai |

Dentro de uma demo: `s` avança um passo, `m` volta pro menu, `q` sai.
A demo 10 não tem tecla própria: pule para a 9 e aperte `s` depois dela.

O menu sobe sozinho os dois alvos em modo `hold` (eles ficam rodando e chamando
`check_passphrase` a cada 2s). Para fazer na mão:

```sh
./target amindneedsbookslikeaswordneedsawhetstone hold &
./target-hardened amindneedsbookslikeaswordneedsawhetstone hold &
```

`target` e `target-hardened` são **o mesmo código**: o primeiro é assinado com
`get-task-allow`, o segundo com hardened runtime e sem entitlements. Toda a
diferença de comportamento entre eles vem da assinatura.

> Pegar o task port de um processo liga `CS_INVALID_ALLOWED` nele até ele morrer.
> As demos que leem o `csflags` do alvo (8 e 9) precisam de alvos novos para
> mostrar o antes/depois: aperte `t` antes.

As demos com `lldb` (3 e 7) podem pedir senha de administrador: com o Developer
Mode desligado, o macOS pede autorização para debugar.

## As demos, uma por uma

Cada página explica o que a demo mostra, como rodar, a saída esperada (medida) e
por que acontece.

| # | demo | em uma linha |
|---|---|---|
| 1 | [DYLD_INTERPOSE](docs/demos/01-interpose.md) | o `dyld` troca `check_passphrase` antes da `main()`; sem kernel, sem permissão |
| 2 | [o binário parado](docs/demos/02-binario.md) | `nm`, `otool` e `disarm`: funções e onde a senha mora, sem processo vivo |
| 3 | [detect_debugger](docs/demos/03-detect-debugger.md) | o anti-debug pega o lldb: `P_TRACED=1`, `CS_DEBUGGED` |
| 4 | [lendo a senha da memória](docs/demos/04-reveal-password.md) | `task_for_pid` + `mach_vm_read` num processo vivo |
| 5 | [alvo hardened](docs/demos/05-hardened.md) | o mesmo comando: `(os/kern) failure (0x5)` |
| 6 | [entitlements](docs/demos/06-entitlements.md) | o `vmmap` tem uma parede de entitlements; a nossa tool, nenhum |
| 7 | [a trap -45](docs/demos/07-trap.md) | `mov x16, #-45` + `svc #0x80`; `x0` = 0 contra 5 |
| 8 | [csflags](docs/demos/08-csflags.md) | tudo cabe numa palavra de 32 bits que o AMFI escreve no `exec()` |
| 9 | [hddb: breakpoint sem ptrace](docs/demos/09-hddb.md) | `brk #0` + porta de exceção Mach; `P_TRACED` nunca acende |
| 10 | [interpose no xpc_pipe_routine](docs/demos/10-xpc-spy.md) | o clip que abre a talk: pedido e resposta XPC da libinfo |

## Experimentos

Além das demos, dois experimentos geram as tabelas usadas nos slides:

### SIP e `task_for_pid` — `./sip_matrix.sh`

Mede `task_for_pid` nos quatro flavors (control, read, inspect, name), `csflags`,
`DYLD_INSERT_LIBRARIES` e `lldb` contra alvos novos, incluindo o `launchd`. Rode
como usuário e como root:

```sh
./sip_matrix.sh
sudo ./sip_matrix.sh
```

O script detecta o estado do SIP sozinho e grava `results/sip-<on|off|custom>-<user|root>.txt`.
Para medir os outros estados é preciso reiniciar em Recovery e usar `csrutil`
(`disable`, ou `enable --without debug`). As conclusões e os comandos de
verificação estão em [`docs/sip_research.md`](docs/sip_research.md).

### O que o hook de XPC vê — `./xpc_paths.sh`

Cinco caminhos de XPC (`getpwnam`, `xpc_connection`, `NSXPCConnection`,
`CFPreferences`), cada um contado pelo hook da demo 10. Com `--lldb` (num
terminal de verdade), conta também com breakpoint. Grava `results/xpc-paths.txt`
e `results/xpc-paths-lldb.txt`. Explicado na [demo 10](docs/demos/10-xpc-spy.md).

### Regravando os clips — `./record.sh`

Os clips dos slides são gravações reais em [asciinema](https://asciinema.org),
em `slides/debugging-macos-deep-dive/public/casts/`. Para regravar:

```sh
./record.sh                 # todos
./record.sh xpc_spy         # só um: d1_interpose d4_reveal d3_lldb_detect d9_hddb_break xpc_spy
```

O script reinicia os alvos quando precisa e troca seus caminhos pessoais por
`./` e `~` nas gravações.

## Rodando os slides localmente

Os slides são [Slidev](https://sli.dev), em `slides/debugging-macos-deep-dive/`.

```sh
cd slides/debugging-macos-deep-dive
deno install                                 # dependências; uma vez só
deno run -A npm:@slidev/cli                  # servidor local em http://localhost:3030
```

- **Notas do apresentador:** `http://localhost:3030/presenter`.
- **Build estático:** `deno run -A npm:@slidev/cli build` (sai em `dist/`).
- **Exportar PNG/PDF:** o `export` precisa de um Chrome. O Chromium do Playwright
  fica bloqueado de propósito no `deno.json`; aponte para o seu Chrome:

  ```sh
  deno run -A npm:@slidev/cli export --format pdf \
    --executable-path "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  ```

Os clips tocam sozinhos quando o slide entra, e voltam para o começo se você
voltar no slide.

## Estrutura do repo

```text
build.sh, demo.sh, *.sh     scripts — rodam da raiz; binários compilados ficam aqui também
src/                        código C / Objective-C e o plist de entitlements
gen/                        saída do mig (gerada pelo build.sh, ignorada pelo git)
docs/                       notas da talk (notes.txt), roteiro (demo.txt), pesquisa do SIP
docs/demos/                 uma página por demo
results/                    saída dos experimentos (sip_matrix.sh, xpc_paths.sh)
slides/                     o deck Slidev e os clips gravados
tools/                      ferramentas de terceiros (disarm); não versionado
```

Para quem for mexer: [`docs/notes.txt`](docs/notes.txt) é a fonte da verdade
técnica da talk, e [`docs/demo.txt`](docs/demo.txt) é o roteiro do palco.
