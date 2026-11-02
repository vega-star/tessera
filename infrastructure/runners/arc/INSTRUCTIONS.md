# ARC — Actions Runner Controller

**Idioma:** Português (Brasil) | [English](INSTRUCTIONS.en.md)

Este diretório contém a configuração do ARC v2 (modo de conjuntos de escala).
Um único módulo Terraform e o arquivo `arc.mk` atendem a dois destinos:

| Configuração | Cluster | Arquivos |
|---|---|---|
| `MODE=local` (padrão) | kind local | `local/local.tfvars` e `local/secrets.tfvars` |
| `MODE=enterprise` | Qualquer cluster acessível via kubeconfig | `enterprise/enterprise.tfvars` e `enterprise/secrets.tfvars` |

As configurações locais usam os respectivos arquivos `.example`. Os arquivos
com credenciais e valores específicos do ambiente não devem ser versionados.

## Estrutura

```text
arc/
├── arc.mk
├── main.tf, variables.tf, outputs.tf, versions.tf
├── module/
├── local/
│   ├── local.tfvars.example
│   ├── secrets.tfvars.example
│   └── LOCAL_GUIDE.md
├── enterprise/
│   ├── enterprise.tfvars.example
│   ├── secrets.tfvars.example
│   └── ENTERPRISE_GUIDE.md
├── scripts/
└── charts/              # cache gerado, ignorado pelo Git
```

Ambos os modos usam o mesmo módulo, charts e alvos de observabilidade. O modo
local pré-carrega a imagem do controller no kind; o modo enterprise usa a
imagem disponível no cluster.

## Iniciar ARC localmente

O cluster kind precisa estar ativo:

```sh
make apply
cp infrastructure/runners/arc/local/local.tfvars.example \
  infrastructure/runners/arc/local/local.tfvars
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
# Revise as configurações e preencha as credenciais localmente.
make arc-setup
make arc-validate
```

O Makefile raiz encaminha os alvos `arc-*` para `arc.mk` com `MODE=local`.
Consulte o [guia local](local/LOCAL_GUIDE.md) para os detalhes de configuração.

## Usar ARC em outro cluster

Configure `enterprise/enterprise.tfvars` e
`enterprise/secrets.tfvars`. Para evitar selecionar o modo local por engano,
execute `arc.mk` com o modo explícito:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
```

Consulte o [guia enterprise](enterprise/ENTERPRISE_GUIDE.md).

## Configuração e credenciais

- `runner_pools` define os conjuntos de escala e os rótulos `runs-on`.
- `github_config_url` define o repositório ou organização que receberá os
  runners.
- Tokens PAT e credenciais do GitHub App devem ficar em
  `$(MODE)/secrets.tfvars` ou em variáveis de ambiente.
- Não adicione arquivos reais `.tfvars`, chaves, tokens ou estado Terraform ao
  Git.

## Diagnóstico

No modo local, use `make arc-status`, `make arc-runners`, `make arc-logs`,
`make arc-events`, `make arc-debug` e `make arc-validate`. Para o modo
enterprise, execute os mesmos alvos em `arc.mk` com `MODE=enterprise`.

O Act não executa jobs nos runners ARC: use `make dotnet`, `make java`,
`make java-medium` ou `make python` para executar exemplos localmente com Act.
