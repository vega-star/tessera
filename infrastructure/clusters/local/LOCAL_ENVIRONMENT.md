# Ambiente local

**Idioma:** Português (Brasil) | [English](LOCAL_ENVIRONMENT.en.md)

Este diretório contém a infraestrutura local do Tessera, provisionada com
Terraform e [kind](https://kind.sigs.k8s.io/). O stack configura:

- um cluster kind local;
- a criação/carregamento das imagens de contêiner;
- um namespace Kubernetes;
- a implantação da aplicação pelo chart Helm.

O diretório `infrastructure/clusters/remote/` está reservado para uma futura
implementação de cluster remoto.

## Arquivos

- [`main.tf`](main.tf): recursos e provisionamento do cluster e da aplicação.
- [`variables.tf`](variables.tf): entradas do stack.
- [`outputs.tf`](outputs.tf): nome do cluster, contexto, namespace e URL.
- [`versions.tf`](versions.tf): versão do Terraform e providers.
- [`local.mk`](local.mk): alvos para inicializar, planejar e operar o stack.
- [`.tfvars`](.tfvars): valores padrão locais.
- [`../../chart/Chart.yaml`](../../chart/Chart.yaml): metadados do chart da aplicação.

## Pré-requisitos

Instale no host que executará a infraestrutura:

- Docker;
- kind;
- kubectl;
- Helm;
- Terraform.

## Como funciona

O Terraform executa as seguintes etapas:

1. Cria ou reutiliza o cluster kind com um mapeamento de porta NodePort para a
   porta do host.
2. Carrega a imagem configurada no cluster.
3. Garante que o namespace definido exista.
4. Instala ou atualiza a release Helm.

O kubeconfig local padrão é `.kube/config`, dentro deste diretório, evitando
alterações no `~/.kube/config` do usuário.

## Variáveis locais

O arquivo de valores usado por padrão é [`.tfvars`](.tfvars). Os valores de
imagem, release, cluster e portas devem ser ajustados ao serviço que será
implantado.

Se a imagem configurada não estiver disponível localmente, o stack tenta criar
uma imagem de fallback usando uma imagem base já presente no Docker. Essa opção
mantém o fluxo testável sem depender de um registry remoto.

## Comandos

Na raiz do repositório, o Makefile encaminha estes alvos para `local.mk`:

```sh
make init
make plan
make apply
make output
make status
make pods
make services
```

Também é possível executá-los diretamente:

```sh
make -C infrastructure/clusters/local -f local.mk plan
```

Para remover os recursos gerenciados pelo Terraform, execute `make destroy`.
Para remover também o cluster kind, use `make cluster-delete` depois de revisar
o que será excluído.

## Integração com CI/CD

O workflow de CD em
[`local-cd.yml`](../../../.github/workflows/local-cd.yml)
chama a action
[`deploy-via-helm`](../../../organizations/Local-Actions/deploy-via-helm/action.yml).
A action prepara a imagem e executa o Terraform no diretório
`infrastructure/clusters/local/`.

## Migração de nomes

O projeto e os valores padrão foram renomeados de Panoptes para Tessera. O
estado local do Terraform e clusters já existentes podem ainda conter os nomes
anteriores. Antes de executar `apply` ou `destroy`, revise o plano e decida como
migrar ou recriar o cluster; não apague recursos automaticamente.

## Próxima evolução

Quando `infrastructure/clusters/remote/` for implementado, ele deverá manter
conceitos equivalentes — cluster, imagem, isolamento por namespace e ciclo de
vida Helm — sem compartilhar estado local.
