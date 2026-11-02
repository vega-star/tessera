# Exemplo .NET do Tessera

**Idioma:** Português (Brasil) | [English](README.en.md)

Projeto .NET simples usado para validar o pipeline de build do Tessera.

## Estrutura

- `src/Tessera/`: aplicação de exemplo.
- `src/Tessera.Lib/`: biblioteca compartilhada.
- `tests/Tessera.Tests/`: testes automatizados.
- `tessera.sln`: solução usada pelo build.
- `repo.env`: configuração local do projeto para o Act.

## Build e testes locais

```sh
dotnet test projects/dotnet/tessera.sln
```

## Executar o workflow com Act

```sh
act workflow_dispatch \
  -W projects/dotnet/.github/workflows/local-deploy-dev.yml \
  --var-file projects/dotnet/repo.env
```
