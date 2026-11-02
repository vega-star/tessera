# Runners self-hosted do GitHub Actions

**Idioma:** Português (Brasil) | [English](ABOUT_SELF_HOSTING.en.md)

O Tessera oferece duas opções para executar jobs do GitHub Actions em runners
gerenciados por você:

| Opção | Implantação | Escalabilidade | Uso indicado |
|---|---|---|---|
| Runner único | Contêiner Docker | Manual | Desenvolvimento e pipelines pequenos |
| ARC | Kubernetes com escalabilidade automática | Baseada na fila de jobs | Vários projetos e equipes |

Use runners self-hosted somente com repositórios e workflows confiáveis.

## Opção 1: runner Docker único

O runner individual é executado em um contêiner Docker. Na raiz do repositório:

```sh
make build
make runner-build
make runner-start \
  GITHUB_URL=https://github.com/<organizacao>/<repositorio> \
  RUNNER_TOKEN=<token-de-registro>
```

Crie o token temporário nas configurações do repositório ou da organização,
conforme o escopo indicado por `GITHUB_URL`. Não grave o token no repositório.

Use `make runner-status`, `make runner-logs` e `make runner-stop` para
acompanhar e encerrar o runner.

## Opção 2: Actions Runner Controller (ARC)

O ARC executa runners efêmeros em Kubernetes e pode manter vários pools. O
Tessera usa um único módulo Terraform em
[`arc/`](arc/) com duas configurações.

### ARC local

O modo local usa o cluster kind criado em `infrastructure/clusters/local/`:

```sh
make apply
cp infrastructure/runners/arc/local/local.tfvars.example \
  infrastructure/runners/arc/local/local.tfvars
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
# Edite os arquivos locais com os valores e credenciais necessários.
make arc-setup
make arc-validate
```

Consulte o [guia local do ARC](arc/local/LOCAL_GUIDE.md) antes de implantar.

### ARC em outro cluster

Configure os arquivos de `infrastructure/runners/arc/enterprise/` e execute o
Makefile do módulo com o modo explícito:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
```

Consulte o [guia enterprise do ARC](arc/enterprise/ENTERPRISE_GUIDE.md).

## Segurança

- Não use runners self-hosted com repositórios públicos ou pull requests não
  confiáveis.
- O acesso ao socket Docker concede controle amplo sobre o daemon; limite-o a
  workflows confiáveis.
- Mantenha tokens e chaves privadas em arquivos locais ignorados ou em um
  gerenciador de segredos.
- Prefira GitHub App para ARC quando precisar de gerenciamento contínuo de
  credenciais.

## Navegação

| Solução | Guia de referência | Arquivos principais |
|---|---|---|
| Runner Docker | [speckit.runner.md](self-host/speckit.runner.md) | `self-host/runner.dockerfile`, `self-host/runner-entrypoint.sh` |
| ARC local | [speckit.arc.md](arc/speckit.arc.md) | `arc/local/local.tfvars.example`, `arc/main.tf` |
| ARC enterprise | [speckit.arc.md](arc/speckit.arc.md) | `arc/enterprise/enterprise.tfvars.example`, `arc/main.tf` |

Para diagnósticos, use `make runner-logs` no runner Docker ou `make arc-debug`
no modo ARC local. Para o modo enterprise, execute `arc-debug` com
`MODE=enterprise` no diretório do módulo.
