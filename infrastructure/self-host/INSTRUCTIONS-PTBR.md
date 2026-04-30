# GitHub Actions Runner Self-hosted — Instruções de Configuração

Este documento é um **módulo independente** para construir e configurar uma imagem
semi-permanente de runner *self-hosted* do GitHub Actions. Pode ser integrado a
qualquer projeto.

A **imagem do runner *self-hosted*** é construída a partir do arquivo
[`runner.dockerfile`](runner.dockerfile), que estende uma imagem base com ferramentas
de CI/CD e baixa automaticamente os binários do GitHub Actions runner durante o build.

---

## Índice

1. [Pré-requisitos](#1-pré-requisitos)
2. [Construir a Imagem do Runner](#2-construir-a-imagem-do-runner)
3. [Obter um Token de Registro](#3-obter-um-token-de-registro)
4. [Configuração Local (Docker)](#4-configuração-local-docker)
   - 4.1 [Executar o contêiner](#41-executar-o-contêiner)
   - 4.2 [Registrar o runner](#42-registrar-o-runner)
   - 4.3 [Iniciar escuta de jobs](#43-iniciar-escuta-de-jobs)
   - 4.4 [Persistir o runner entre reinicializações](#44-persistir-o-runner-entre-reinicializações)
5. [Configuração Local (Bare-metal / VM)](#5-configuração-local-bare-metal--vm)
   - 5.1 [Instalar dependências](#51-instalar-dependências)
   - 5.2 [Registrar o runner](#52-registrar-o-runner)
   - 5.3 [Instalar como serviço systemd](#53-instalar-como-serviço-systemd)
6. [Configuração em Nuvem (Kubernetes / Helm)](#6-configuração-em-nuvem-kubernetes--helm)
   - 6.1 [Construir e enviar a imagem](#61-construir-e-enviar-a-imagem)
   - 6.2 [Criar o secret do token de registro](#62-criar-o-secret-do-token-de-registro)
   - 6.3 [Implantar via Helm](#63-implantar-via-helm)
   - 6.4 [Verificar a implantação](#64-verificar-a-implantação)
7. [Labels e Grupos de Runners](#7-labels-e-grupos-de-runners)
8. [Remover um Runner](#8-remover-um-runner)
9. [Considerações de Segurança](#9-considerações-de-segurança)
10. [Solução de Problemas](#10-solução-de-problemas)

---

## 1. Pré-requisitos

| Requisito | Versão mínima | Notas |
|-----------|---------------|-------|
| Docker | 20.10+ | Obrigatório para construir a imagem |
| `curl` | qualquer | Para baixar binários do runner |
| Conta GitHub com acesso **Admin** | — | Para obter tokens de registro |
| kubectl | v1.28+ | *(Somente para Kubernetes)* |
| Helm | v3.14+ | *(Somente para Kubernetes)* |
| Registro de contêineres | — | *(Somente para Kubernetes remoto)* |

> **Nota:** O runner deve conseguir alcançar `https://github.com` e
> `https://api.github.com` na porta 443.

---

## 2. Construir a Imagem do Runner Self-hosted

A imagem do runner é construída estendendo uma imagem base com ferramentas de CI/CD
instaladas (JDK, .NET, Python, Node, Docker CLI, etc.).

### Pré-requisitos de construção

Você precisa ter uma imagem base disponível localmente. Exemplo:

```bash
# Construa sua imagem base com ferramentas de CI (ou use uma existente)
docker build -t seu-projeto/ci-tools:1.0 -f seu-ci-tools.dockerfile .
```

### Construir a imagem do runner

```bash
# Definir versão e hash do runner
RUNNER_VERSION=2.334.0
RUNNER_SHA256=048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271
BASE_IMAGE=seu-projeto/ci-tools:1.0
RUNNER_IMAGE=seu-projeto/self-hosted-runner:1.0

# Construir
docker build \
  --build-arg BASE_IMAGE="${BASE_IMAGE}" \
  --build-arg RUNNER_VERSION="${RUNNER_VERSION}" \
  --build-arg RUNNER_SHA256="${RUNNER_SHA256}" \
  -t "${RUNNER_IMAGE}" \
  -f runner.dockerfile \
  .
```

Isso produz a imagem **`seu-projeto/self-hosted-runner:1.0`** localmente. Os binários
do GitHub Actions runner são baixados, verificados via SHA256 e as dependências instaladas
automaticamente durante o build.

### Atualizar a versão do runner

Para usar uma versão diferente do runner:

1. Acesse [https://github.com/actions/runner/releases](https://github.com/actions/runner/releases)
2. Localize a versão desejada e copie o hash SHA256 para `actions-runner-linux-x64-VERSÃO.tar.gz`
3. Atualize as variáveis:

```bash
RUNNER_VERSION=2.NOVA_VERSÃO
RUNNER_SHA256=<novo-hash>
```

4. Reconstrua a imagem com os novos valores

---

## 3. Obter um Token de Registro

Um token com validade limitada (válido por **1 hora**) é necessário pelo `config.sh`
para registrar o runner no GitHub Actions.

### Runner em nível de repositório

1. Navegue até **GitHub → seu repositório → Settings → Actions → Runners**.
2. Clique em **New self-hosted runner**.
3. Copie o valor do `--token` exibido no passo "Configure" — ele se parece com
   `AXXXXXXXXXXXXXXXXXXXXXXXXXX`.

Alternativamente, via API REST (requer um PAT com escopo `repo`):

```bash
curl -s -X POST \
  -H "Authorization: Bearer <PAT>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/<PROPRIETÁRIO>/<REPO>/actions/runners/registration-token \
  | jq -r '.token'
```

### Runner em nível de organização

```bash
curl -s -X POST \
  -H "Authorization: Bearer <PAT>" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/orgs/<ORG>/actions/runners/registration-token \
  | jq -r '.token'
```

---

## 4. Configuração Local (Docker)

### Início Rápido

```bash
# Obtenha um token de registro:
# GitHub → Settings → Actions → Runners → New self-hosted runner → Copie o token

RUNNER_TOKEN="seu-token-aqui"
GITHUB_URL="https://github.com/SUA_ORG/SEU_REPO"
RUNNER_IMAGE="seu-projeto/self-hosted-runner:1.0"

# Criar rede (se não existir)
docker network create local 2>/dev/null || true

# Iniciar o runner
docker run -d \
  --name self-hosted-runner \
  --network local \
  --restart unless-stopped \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e GITHUB_URL="${GITHUB_URL}" \
  -e RUNNER_TOKEN="${RUNNER_TOKEN}" \
  -e RUNNER_NAME=self-hosted-local \
  -e RUNNER_LABELS=self-hosted,linux \
  "${RUNNER_IMAGE}"

# Visualizar os logs
docker logs -f self-hosted-runner

# Parar o runner
docker stop self-hosted-runner
docker rm self-hosted-runner
```

### Formato da URL (Importante)

O formato da `GITHUB_URL` determina de onde o token deve vir:

| URL | Local do token |
|-----|----------------|
| `https://github.com/SUA_ORG` | Configurações da Org → Actions → Runners |
| `https://github.com/SUA_ORG/SEU_REPO` | Configurações do Repo → Actions → Runners |

O script de entrypoint valida o formato da URL e exibe mensagens de erro se houver
incompatibilidade.

### Opções de Configuração

Variáveis de ambiente do contêiner:

| Variável | Obrigatória | Descrição |
|----------|-------------|----------|
| `GITHUB_URL` | Sim | URL do repositório ou organização (veja seção de formato de URL) |
| `RUNNER_TOKEN` | Sim | Token de registro temporário do GitHub |
| `RUNNER_NAME` | Não | Nome do runner (padrão: `self-hosted-runner`) |
| `RUNNER_LABELS` | Não | Labels separadas por vírgula (padrão: `self-hosted,linux`) |

### Ciclo de vida do entrypoint

O script de entrypoint integrado à imagem:
1. Valida o formato da URL na inicialização
2. Registra o runner na primeira execução (verifica a existência do arquivo de credenciais `.runner`)
3. Inicia a escuta de jobs
4. Ao parar o contêiner (SIGTERM), desregistra graciosamente para que o runner não apareça como "Offline"

---

## 5. Configuração Local (Bare-metal / VM)

Use esta abordagem ao executar o runner diretamente em um host Linux ou VM (sem Docker).

### 5.1 Baixar binários do runner

Baixe os binários diretamente do GitHub:

```bash
VERSION=2.334.0
SHA256=048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271

mkdir -p ~/actions-runner
cd ~/actions-runner

# Baixar
curl -fsSL \
  https://github.com/actions/runner/releases/download/v${VERSION}/actions-runner-linux-x64-${VERSION}.tar.gz \
  -o /tmp/runner.tar.gz

# Verificar hash SHA256
echo "${SHA256}  /tmp/runner.tar.gz" | sha256sum --check --status

# Extrair
tar xzf /tmp/runner.tar.gz -C ~/actions-runner
rm /tmp/runner.tar.gz
```

> **Nota:** Use a mesma versão e hash definidos no `runner.dockerfile` para consistência.

### 5.2 Instalar dependências

```bash
cd ~/actions-runner
sudo ./bin/installdependencies.sh
```

Este script instala as dependências de runtime do .NET Core e outras libs exigidas pelo runner.

### 5.3 Registrar o runner

Execute o script de configuração:

```bash
cd ~/actions-runner

./config.sh \
  --url https://github.com/SUA_ORG/SEU_REPO \
  --token <TOKEN_DE_REGISTRO> \
  --name seu-runner \
  --labels self-hosted,linux \
  --unattended
```

**Verificar a conexão (teste interativo):**

```bash
./run.sh
# Saída esperada:
# √ Connected to GitHub
# AAAA-MM-DD HH:MM:SSZ: Listening for Jobs
```

Pressione `Ctrl+C` uma vez confirmado e prossiga para instalar como serviço.

### 5.4 Instalar como serviço systemd

Configure o runner para ser executado automaticamente como serviço do sistema:

```bash
cd ~/actions-runner

# Instalar a unidade de serviço
sudo ./svc.sh install

# Iniciar o serviço
sudo ./svc.sh start

# Verificar status
sudo ./svc.sh status
```

**No Debian/Ubuntu**, suprima prompts do needrestart:

```bash
echo '$nrconf{override_rc}{qr(^actions\.runner\..+\.service$)} = 0;' \
  | sudo tee /etc/needrestart/conf.d/actions_runner_services.conf
```

Referência de gerenciamento do serviço:

| Comando | Propósito |
|---------|-----------|
| `sudo ./svc.sh start` | Iniciar o serviço do runner |
| `sudo ./svc.sh stop` | Parar o serviço do runner |
| `sudo ./svc.sh status` | Verificar saúde do serviço |
| `sudo ./svc.sh uninstall` | Remover a unidade de serviço |

O serviço usa `bin/runsvc.sh` como ponto de entrada e é gerado a partir do template
`bin/actions.runner.service.template`.

---

## 6. Configuração em Nuvem (Kubernetes / Helm)

> Esta seção pressupõe que um cluster já está em execução (por exemplo, provisionado
> por `infrastructure/local/main.tf` com kind, ou um cluster remoto).

O runner é executado como um `Deployment` para que o Kubernetes possa reiniciá-lo
automaticamente se o pod for despejado ou o nó for perdido — tornando-o **semi-permanente**.

### 6.1 Construir e enviar a imagem

**Construir a imagem:**

```bash
RUNNER_VERSION=2.334.0
RUNNER_SHA256=048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271
BASE_IMAGE=seu-projeto/ci-tools:1.0
RUNNER_IMAGE=seu-projeto/self-hosted-runner:1.0

docker build \
  --build-arg BASE_IMAGE="${BASE_IMAGE}" \
  --build-arg RUNNER_VERSION="${RUNNER_VERSION}" \
  --build-arg RUNNER_SHA256="${RUNNER_SHA256}" \
  -t "${RUNNER_IMAGE}" \
  -f runner.dockerfile \
  .
```

**Enviar para registro remoto:**

```bash
REGISTRY=seu-registry.com
RUNNER_IMAGE=seu-projeto/self-hosted-runner:1.0

docker tag "${RUNNER_IMAGE}" "${REGISTRY}/${RUNNER_IMAGE}"
docker push "${REGISTRY}/${RUNNER_IMAGE}"
```

**Para cluster kind local:**

```bash
kind load docker-image "${RUNNER_IMAGE}" --name seu-cluster
```

### 6.2 Criar o secret do token de registro

Armazene o token de registro como um Secret do Kubernetes:

```bash
NAMESPACE=actions-runners
TOKEN_DE_REGISTRO="seu-token-aqui"
GITHUB_URL="https://github.com/SUA_ORG/SEU_REPO"

# Criar namespace
kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

# Criar secret
kubectl create secret generic runner-token \
  --namespace "${NAMESPACE}" \
  --from-literal=RUNNER_TOKEN="${TOKEN_DE_REGISTRO}" \
  --from-literal=GITHUB_URL="${GITHUB_URL}"
```

> Rotacione este secret antes que o token expire (1 hora). Para implantações de longa
> duração, use um GitHub App em vez de um PAT/token de registro e um controlador como
> [actions-runner-controller](https://github.com/actions/actions-runner-controller).

### 6.3 Implantar via Helm

**Criar arquivo de valores (`values-runner.yaml`):**

```yaml
nameOverride: seu-runner

image:
  repository: seu-registry.com/seu-projeto/self-hosted-runner
  tag: "1.0"
  pullPolicy: IfNotPresent

replicaCount: 1

envFrom:
  - secretRef:
      name: runner-token

env:
  - name: RUNNER_NAME
    value: seu-runner-k8s
  - name: RUNNER_LABELS
    value: "self-hosted,linux,kubernetes"
```

**Implantar com Helm:**

```bash
NAMESPACE=actions-runners
CHART_PATH=./seu-chart  # caminho para seu chart Helm
VALUES_FILE=values-runner.yaml

helm upgrade --install seu-runner "${CHART_PATH}" \
  --namespace "${NAMESPACE}" \
  --values "${VALUES_FILE}" \
  --wait
```

> Se não tiver um chart Helm, consulte [Helm Documentation](https://helm.sh/docs/) para criar um, ou use ferramentas como [Kustomize](https://kustomize.io/) para templating de manifests.

### 6.4 Verificar a implantação

```bash
NAMESPACE=actions-runners
DEPLOYMENT=seu-runner

# Verificar pods
kubectl get pods -n "${NAMESPACE}"

# Visualizar logs
kubectl logs -n "${NAMESPACE}" deploy/"${DEPLOYMENT}" -f
# Esperado: "√ Connected to GitHub … Listening for Jobs"

# Verificar no GitHub
# GitHub → Settings → Actions → Runners → seu-runner-k8s (deve aparecer como Idle)
```

---

## 7. Labels e Grupos de Runners

Labels são usadas para direcionar workflows a runners específicos. O conjunto recomendado
para este projeto é:

| Label | Propósito |
|-------|-----------|
| `self-hosted` | Obrigatória pelo GitHub para identificar runners não hospedados |
| `linux` | Seletor de sistema operacional |
| `seu-projeto` | Seletor específico do seu projeto |
| `kubernetes` | *(Somente para Kubernetes)* Distingue runners em nuvem dos locais |
| `docker` | *(Somente para Docker local)* Identifica runners em contêiner |

Referencie um runner *self-hosted* em um workflow:

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux]
```

---

## 8. Remover um Runner

### Remoção interativa

```bash
cd infrastructure/self-host/actions-runner
./config.sh remove --token <TOKEN_DE_REGISTRO>
```

### Via interface do GitHub

Navegue até **Settings → Actions → Runners**, selecione o runner e clique em
**Remove runner**.

### Limpeza no Kubernetes

```bash
helm uninstall self-hosted-runner -n actions-runners
kubectl delete secret runner-token -n actions-runners
```

---

## 9. Considerações de Segurança

- **Apenas repositórios privados.** Runners *self-hosted* não devem ser usados com
  repositórios públicos — um fork pode disparar um PR que executa código arbitrário
  em sua máquina. Veja o [guia de endurecimento de segurança do GitHub](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions).
- **Usuário runner não-root.** O `runner.dockerfile` usa um usuário
  `runner` não-root. Nunca execute com `--allow-run-as-root` a menos que
  seja absolutamente necessário.
- **Acesso ao socket do Docker.** Montar `/var/run/docker.sock` dá ao runner
  controle total sobre o daemon Docker. Restrinja isso a workflows que genuinamente
  precisem, ou use Docker rootless / um sidecar Docker-in-Docker.
- **Rotação de token.** Tokens de registro expiram após 1 hora. Para implantações
  persistentes, use um GitHub App com o
  [actions-runner-controller](https://github.com/actions/actions-runner-controller)
  para lidar com a renovação automática de token.
- **Isolamento de rede.** Conecte runners a uma rede Docker/Kubernetes dedicada
  (`local` neste repositório) e restrinja saída apenas aos domínios exigidos por
  seus workflows.
- **Gerenciamento de secrets.** Nunca armazene `RUNNER_TOKEN` em texto plano no
  repositório. Use Secrets do Kubernetes, secrets do Docker ou um gerenciador de
  secrets (Vault, AWS Secrets Manager, etc.).

---

## 10. Integração com Makefile (Opcional)

Se seu projeto usa Makefile, adicione estes targets para automatizar o runner:

```makefile
# Variáveis do runner
RUNNER_VERSION    ?= 2.334.0
RUNNER_SHA256     ?= 048024cd2c848eb6f14d5646d56c13a4def2ae7ee3ad12122bee960c56f3d271
BASE_IMAGE        ?= seu-projeto/ci-tools:1.0
RUNNER_IMAGE      ?= seu-projeto/self-hosted-runner:1.0
RUNNER_CONTAINER  ?= seu-runner
RUNNER_DOCKERFILE ?= infrastructure/self-host/runner.dockerfile

# Targets
runner-build:
	$(DOCKER) build \
	  --build-arg BASE_IMAGE=$(BASE_IMAGE) \
	  --build-arg RUNNER_VERSION=$(RUNNER_VERSION) \
	  --build-arg RUNNER_SHA256=$(RUNNER_SHA256) \
	  -t $(RUNNER_IMAGE) \
	  -f $(RUNNER_DOCKERFILE) \
	  infrastructure/self-host

runner-start: runner-validate-token
	$(DOCKER) network create local 2>/dev/null || true
	$(DOCKER) run -d \
	  --name $(RUNNER_CONTAINER) \
	  --network local \
	  --restart unless-stopped \
	  -v /var/run/docker.sock:/var/run/docker.sock \
	  -e GITHUB_URL=$(GITHUB_URL) \
	  -e RUNNER_TOKEN=$(RUNNER_TOKEN) \
	  $(RUNNER_IMAGE)

runner-stop:
	$(DOCKER) stop $(RUNNER_CONTAINER) 2>/dev/null || true
	$(DOCKER) rm $(RUNNER_CONTAINER) 2>/dev/null || true

runner-logs:
	$(DOCKER) logs -f $(RUNNER_CONTAINER)

runner-validate-token:
	@[ -n "$(RUNNER_TOKEN)" ] || { echo "ERROR: RUNNER_TOKEN não definido"; exit 1; }
```

---

## 11. Solução de Problemas

| Sintoma | Causa provável | Correção |
|---------|----------------|----------|
| `Must not run with sudo` | Executando `config.sh` como root sem a variável de ambiente | Execute como usuário não-root, ou defina `RUNNER_ALLOW_RUNASROOT=1` (não recomendado) |
| `Dependencies is missing for Dotnet Core 6.0` | Bibliotecas nativas ausentes | Execute `sudo ./bin/installdependencies.sh` |
| Runner mostra **Offline** no GitHub | `run.sh` / serviço parado | Reinicie o serviço: `sudo ./svc.sh start` ou `docker restart self-hosted-runner` |
| `√ Connected to GitHub` e então sai imediatamente | Token já consumido / expirado | Gere um novo token de registro e re-execute `config.sh` |
| Pod reinicia em loop no Kubernetes | Arquivo `.runner` não persistido entre reinicializações | Monte um `PersistentVolumeClaim` em `/actions-runner` para sobreviver a reinicializações do pod |
| Builds Docker falham dentro do runner | Socket do Docker não montado | Adicione `-v /var/run/docker.sock:/var/run/docker.sock` ao contêiner ou especificação do pod |
| `ldd not found` | Imagem base minimalista | Instale `libc-bin`: `apt-get install -y libc-bin` |

Para diagnósticos detalhados do runner:

- **Em contêiner Docker:** `docker exec seu-runner ls -la /actions-runner/_diag/`
- **Em bare-metal:** `ls -la ~/actions-runner/_diag/`
- **Em Kubernetes:** `kubectl exec -n actions-runners pod/seu-runner-... -- ls -la /actions-runner/_diag/`
