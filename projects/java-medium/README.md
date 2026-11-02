# Exemplo Java de média complexidade

**Idioma:** Português (Brasil) | [English](README.en.md)

Projeto Java de média complexidade usado pelo pipeline de CI do Tessera.
Ele amplia o exemplo mínimo `java` com duas classes de serviço:

- `UserService`: cadastro de usuários em memória (criar, buscar, listar,
  renomear, excluir e contar).
- `MathService`: funções utilitárias (fatorial, teste de primalidade,
  limitação de intervalo, MDC e sequência de Fibonacci).

## Build e testes locais

```sh
mvn -B -ntp verify
```

## Executar o workflow com Act

```sh
act workflow_dispatch \
  -W projects/java-medium/.github/workflows/local-deploy-dev.yml \
  --var-file projects/java-medium/repo.env
```
