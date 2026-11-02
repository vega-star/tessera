# Self Update (Local)

**Idioma:** Português (Brasil) | [English](README.en.md)

Variante local da action [Self Update](../self-update/). Ela sincroniza os
workflows chamadores de `organizations/Local-Core/reusable-callers/` com o
diretório `.github/workflows/` de um projeto. Usa comparação por checksum e
cópia de arquivos; não requer API do GitHub, token entre repositórios ou GitHub
App.

## Diferenças em relação à versão enterprise

| Aspecto | Self Update | Self Update (Local) |
|---|---|---|
| Origem dos callers | API do GitHub (`[ENT]-Core/reusable-callers`) | Caminho local no monorepo |
| Autenticação | `callers-token` | Nenhuma |
| Commit e push | Sim | Somente em CI; ignorados no Act (`ACT=true`) |
| Escopo | Entre repositórios | Monorepo |

## Entradas

| Entrada | Obrigatória | Descrição |
|---|---|---|
| `language` | Sim | Linguagem do projeto: `dotnet`, `java`, `node` ou `python` |
| `project-dir` | Sim | Caminho relativo à raiz do monorepo (ex.: `projects/dotnet`) |

## Funcionamento

1. Lê `definition.yaml` para identificar os callers exigidos pela linguagem.
2. Compara cada caller canônico com os arquivos em
   `projects/<project>/.github/workflows/`.
3. Copia arquivos ausentes ou com checksum diferente.
4. Em CI, cria um commit com as alterações. Em execuções locais com Act, não
   cria commit.

## Execução manual

Cada projeto deve conter `local-self-update.yml`, distribuído por esta action.
Para sincronizar manualmente:

```sh
act push -W projects/<project>/.github/workflows/local-self-update.yml \
  --var-file projects/<project>/repo.env
```
