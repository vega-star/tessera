# Exemplo Python

**Idioma:** Português (Brasil) | [English](README.en.md)

Projeto Python mínimo usado pelo pipeline de CI do Tessera.

## Build e testes locais

```sh
python3 -m pip install -e .
python3 -m pip install pytest
pytest -q
```

## Executar o workflow com Act

```sh
act workflow_dispatch \
  -W projects/python/.github/workflows/local-deploy-dev.yml \
  --var-file projects/python/repo.env
```
