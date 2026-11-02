# Modo enterprise — implantação do ARC

**Idioma:** Português (Brasil) | [English](ENTERPRISE_GUIDE.en.md)

Este guia descreve como implantar o ARC em um cluster Kubernetes configurado
por kubeconfig. O modo `enterprise` também pode apontar para um cluster kind,
mas o modo local é preferível para o desenvolvimento local.

## Pré-requisitos

- Terraform 1.7 ou superior;
- kubectl 1.28 ou superior;
- Helm 3.12 ou superior;
- curl e jq;
- kubeconfig válido com acesso ao cluster de destino.

Docker e kind não são necessários se o cluster não for local.

## 1. Configurar `enterprise.tfvars`

Na raiz do repositório:

```sh
cp infrastructure/runners/arc/enterprise/enterprise.tfvars.example \
  infrastructure/runners/arc/enterprise/enterprise.tfvars
```

Configure `kubeconfig_path`, `kube_context`, `github_config_url` e ao menos um
pool em `runner_pools`. Use somente nomes de organização/repositório que você
tenha autorização para administrar.

## 2. Configurar credenciais

Copie o modelo de segredos e preencha-o localmente:

```sh
cp infrastructure/runners/arc/enterprise/secrets.tfvars.example \
  infrastructure/runners/arc/enterprise/secrets.tfvars
```

O modo PAT requer um token com o escopo adequado ao destino. Para usar GitHub
App, configure `auth_type = "app"` em `enterprise.tfvars` e preencha o ID do
App, o ID da instalação e a chave privada em `secrets.tfvars`.

Nunca versione o arquivo de segredos nem inclua valores reais em logs.

## 3. Implantar

Use o Makefile do módulo e informe o modo explicitamente:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-plan MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
```

O alvo `arc-apply` inicializa o Terraform, baixa os charts, verifica o acesso
ao cluster e aplica a configuração.

## 4. Verificar

```sh
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-status MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-runners MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-output MODE=enterprise
```

Configure workflows com o rótulo `runs-on` retornado por `arc-output`.
Runners surgem quando jobs compatíveis são despachados.

## Solução de problemas

| Sintoma | Causa provável | Ação |
|---|---|---|
| Kubeconfig não encontrado | `kubeconfig_path` inválido | Corrija o caminho ou defina `KUBECONFIG` |
| `401 Bad credentials` | Token revogado ou escopos incorretos | Atualize `enterprise/secrets.tfvars` e reaplique |
| `404` no registro do runner | URL ou permissões do App incorretas | Confira `github_config_url` e a instalação do App |
| Nenhum runner disponível | Job usa outro rótulo ou ainda não foi iniciado | Compare `runs-on` com `arc-output` |
| Controller sem escala de runners | Falha de autenticação ou reconciliação | Consulte `arc-logs` e `arc-validate` |

## Alteração de credenciais

Atualize `enterprise/secrets.tfvars`, execute `arc-apply` com
`MODE=enterprise` e confirme o estado com `arc-validate`.
