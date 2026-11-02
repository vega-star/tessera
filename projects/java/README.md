# Exemplo Java

**Idioma:** Português (Brasil) | [English](README.en.md)

Projeto Java e Maven mínimo usado pelo pipeline de CI do Tessera.

## Build e testes locais

```sh
mvn -B -ntp verify
```

## Executar o workflow com Act

```sh
act workflow_dispatch \
  -W projects/java/.github/workflows/local-deploy-dev.yml \
  --var-file projects/java/repo.env
```
