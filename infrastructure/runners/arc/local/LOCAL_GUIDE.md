# Modo local — implantação do ARC

**Idioma:** Português (Brasil) | [English](LOCAL_GUIDE.en.md)

Este guia descreve a implantação do ARC no cluster kind criado em
`infrastructure/clusters/local/`. `MODE=local` é o padrão.

## Pré-requisitos

- Terraform 1.7 ou superior;
- kubectl 1.28 ou superior;
- Helm 3.12 ou superior;
- kind 0.24 ou superior;
- Docker 20.10 ou superior;
- curl e jq;
- cluster kind iniciado com `make apply` na raiz do Tessera.

## 1. Configurar arquivos locais

Na raiz do repositório:

```sh
cp infrastructure/runners/arc/local/local.tfvars.example \
  infrastructure/runners/arc/local/local.tfvars
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
```

Revise `local/local.tfvars`, em especial `github_config_url`, `arc_namespace`
e `runner_pools`. Preencha `local/secrets.tfvars` com um token PAT ou
credenciais do GitHub App. Não versione esses arquivos.

## 2. Implantar

```sh
make arc-setup
```

O alvo baixa os charts, prepara a imagem do controller para o kind e executa
`terraform apply`. Para executar as etapas separadamente:

```sh
make arc-pull-charts
make arc-load-images
make arc-apply
```

Esses alvos do Makefile raiz usam `MODE=local`.

## 3. Verificar

```sh
make arc-validate
make arc-status
make arc-runners
make arc-logs
make arc-output
```

Use o valor `runner_scale_set_name` exibido por `make arc-output` em
`runs-on` nos workflows. O rótulo padrão está em
`infrastructure/runners/arc/local/local.tfvars.example`.

## Carregamento da imagem do controller

Antes do Terraform aplicar o chart, a imagem do controller precisa estar
disponível no containerd do kind. `arc-load-images` tenta baixar e carregar a
imagem; os scripts em `infrastructure/runners/arc/scripts/` dão suporte ao
fallback.

## Solução de problemas

| Sintoma | Causa provável | Ação |
|---|---|---|
| Cluster kind indisponível | O cluster ainda não foi iniciado | Execute `make apply` na raiz |
| `ImagePullBackOff` | Imagem não carregada no kind | Execute `make arc-load-images` |
| `401 Bad credentials` | Token ausente, inválido ou sem escopo | Atualize `local/secrets.tfvars` e reaplique |
| `404` no registro do runner | `github_config_url` incorreta | Confira a URL e as permissões do App |
| Listener não inicia | Falha de autenticação ou configuração | Execute `make arc-validate` e consulte `make arc-logs` |

## Remover

```sh
make arc-destroy
```

Isso remove as releases do ARC, mas mantém o cluster kind. Para excluir o
cluster também, revise os recursos e execute `make cluster-delete`.
