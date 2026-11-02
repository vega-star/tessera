# Tessera — Framework modular para testes de Actions

**Idioma:** Português (Brasil) | [English](README.en.md)

O Tessera é um boilerplate para desenvolver, testar e validar GitHub Actions
localmente. Ele combina [Act](https://github.com/nektos/act), Terraform,
imagens de contêiner e um cluster local `kind` para permitir que equipes
validem mudanças antes de levá-las a um ambiente compartilhado.

O repositório é um monorepo com projetos de exemplo em diferentes linguagens e
um pipeline de CI/CD composto por actions e workflows reutilizáveis.

## Estrutura do repositório

- `organizations/`: simula as organizações GitHub que concentram actions e
  templates de chamadas.
  - `Local-Actions/`: actions compostas e atômicas, como `build-dotnet/`,
    `build-python/`, `modular-build/`, `deploy-via-helm/` e `self-update-local/`.
  - `Local-Automation/`: automações administrativas, incluindo
    `manage-repos/`.
  - `Local-Core/`: modelos canônicos de workflows chamadores.
    - `reusable-callers/.github/workflows/`: modelos canônicos de workflows
      para os projetos.
- `.github/workflows/`: workflows reutilizáveis `local-ci.yml` e `local-cd.yml`,
  além da matriz do monorepo.
- `projects/`: projetos de exemplo com código, testes, `repo.env` e cópias dos
  workflows chamadores.
- `infrastructure/`: Terraform, imagens Docker, chart Helm e infraestrutura
  dos runners.
- `automation/`: scripts operacionais, manifesto de ferramentas e speckits.
- `.github/agents/`: agentes de workspace para arquitetura, DevOps e manutenção
  do boilerplate.

## Arquitetura do pipeline

```text
projects/<projeto>/.github/workflows/local-deploy-*.yml
  └─ .github/workflows/local-ci.yml
       └─ organizations/Local-Actions/modular-build/
            └─ organizations/Local-Actions/build-<linguagem>/
```

Os projetos mantêm cópias dos workflows chamadores canônicos. O `repo.env` de
cada projeto fornece `LANGUAGE`, `LANGUAGE_VERSION` e `PROJECT_DIR` para os
testes locais com Act.

O workflow de matriz [matrix-build.yml](.github/workflows/matrix-build.yml)
chama o workflow reutilizável de CI para os projetos de exemplo. Ele é
acionado manualmente; localmente, use os alvos Makefile abaixo.

## Começar

Consulte `automation/env/pkglist` para a lista de ferramentas necessárias.
Depois de instalar Docker e os pré-requisitos do projeto:

```sh
make setup
make build
make matrix
```

Para executar um projeto individual:

```sh
make dotnet
make java
make java-medium
make python
```

Os comandos `make dotnet-dry`, `make java-dry` e `make python-dry` permitem
inspecionar as execuções do Act sem iniciar os jobs. Os artefatos de build são
salvos em `.outputs/`.

Para executar um workflow de projeto diretamente:

```sh
act workflow_dispatch \
  -W projects/dotnet/.github/workflows/local-deploy-dev.yml \
  --var-file projects/dotnet/repo.env
```

O [.actrc](.actrc) configura a imagem local do runner e desativa downloads
automáticos de imagens. Para reconstruí-la, use `make build`; para abrir um
shell nela, use `make image-shell`.

## Infraestrutura local

O cluster de desenvolvimento é provisionado com kind e Terraform em
`infrastructure/clusters/local/`. Os alvos do Makefile raiz encaminham para
`local.mk`:

```sh
make init
make plan
make apply
make status
```

Para apagar somente os recursos gerenciados pelo Terraform, use `make destroy`.
Para excluir também o cluster kind, use `make cluster-delete`.

O Tessera também inclui uma configuração do Actions Runner Controller (ARC) em
`infrastructure/runners/arc/`. O fluxo local de configuração é:

```sh
make apply
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
# Preencha as credenciais no arquivo local, sem adicioná-lo ao Git.
make arc-setup
make arc-validate
```

Para usar ARC em outro cluster, configure os arquivos em
`infrastructure/runners/arc/enterprise/` e invoque `arc.mk` com
`MODE=enterprise`. Consulte os guias de ARC e runners em
`infrastructure/runners/`.

## Documentação

Os guias gerais estão disponíveis em português, com uma versão em inglês ao
lado de cada arquivo (`*.en.md`). Arquivos de agentes e speckits são mantidos
em seu formato próprio.

## Segurança e configuração

- Não versione tokens, chaves privadas, arquivos `secrets.tfvars` ou estado do
  Terraform.
- Use os arquivos `.example` como modelos e forneça credenciais somente por
  arquivos locais ignorados pelo Git ou por variáveis de ambiente.
- Antes de executar operações Terraform destrutivas, revise o plano.
- Runners self-hosted devem ser usados somente com workflows e repositórios
  confiáveis.
