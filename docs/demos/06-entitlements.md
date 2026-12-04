# Demo 6 — entitlements lado a lado

> `./demo.sh` → **6**

## O que mostra

Por que o `vmmap` da Apple consegue ler qualquer processo e o nosso `hddb` não:
um tem uma parede de entitlements, o outro não tem nenhum.

## Como rodar

```sh
codesign -d --entitlements - /usr/bin/vmmap
codesign -d --entitlements - ./hddb
```

## O que você deve ver

O `vmmap` (resumido, só as chaves):

```text
[Key] com.apple.developer.kernel.extended-virtual-addressing
[Key] com.apple.private.dt.instruments.dtservicehub.client
[Key] com.apple.private.iosurfaceinfo
[Key] com.apple.private.security.storage.AppDataContainers
[Key] com.apple.rootless.datavault.metadata
[Key] com.apple.security.iokit-user-client-class
[Key] com.apple.system-task-ports.read
[Key] com.apple.system-task-ports.read.safe
```

O `hddb`:

```text
Executable=~/labs/hddb
```

Nada de `[Dict]`: não temos entitlement nenhum.

## Por que importa

- `com.apple.system-task-ports.read` é o que dá ao `vmmap` o task port de
  **leitura** de outros processos. Entitlements `com.apple.private.*` só valem em
  binários assinados pela Apple — você não consegue dar isso para a sua tool.
- `.read.safe` não está documentado e não aparece no xnu open source; quem aplica
  é o AMFI. Ele aparece também em `leaks`, `heap` e `sample`.
- Então a diferença entre a ferramenta da Apple e a nossa não é técnica: é
  assinatura. O que o kernel olha é o que o AMFI escreveu — veja a
  [demo 8](08-csflags.md).

## Arquivos

nenhum — só `codesign`
