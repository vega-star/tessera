# manage-repos

**Idioma:** Português (Brasil) | [English](README.en.md)

Workflows do GitHub Actions para criar e administrar repositórios de uma
organização GitHub usando Terraform. Todas as operações Terraform são
autenticadas por um **GitHub App**; tokens pessoais não são gravados no estado.

## Funcionamento

```text
workflow_dispatch
  └── create-repo.yml / destroy-repo.yml
        ├── actions/create-github-app-token   (organização de destino)
        ├── actions/create-github-app-token   ([ENT]-Core — leitura dos callers)
        ├── Terraform init / seleção do workspace
        └── Terraform apply / destroy
              ├── github_repository
              ├── github_branch_default
              ├── github_repository_file  (CODEOWNERS, workflows, chart Helm)
              ├── github_repository_environment  (DEV / HML / PRD)
              ├── github_repository_ruleset  (proteção de branch e CodeQL)
              └── github_actions_variable  (LANGUAGE, LANGUAGE_VERSION, IMAGE_NAME, AWS_REGION)
```

## Convenção de placeholders `[ENT]`

Os campos `[ENT]` e `[ent]` são específicos de cada empresa e precisam ser
substituídos antes da implantação em uma organização real. Os valores abaixo
ainda não usam a convenção e precisam ser revisados:

| Valor | Tipo | Referências | Localizações |
|---|---|---:|---|
| `vega-star` | Organização GitHub / autoria | **2** | `.github/workflows/create-repo.yml:3`, `.github/workflows/destroy-repo.yml:3` |
| `devops-team` | Slug de equipe GitHub (CODEOWNERS) | **2** | `src/main.tf:27` (×2 na mesma string `content`) |
| `sandbox-approvers` | Slug de equipe GitHub (revisores HML) | **1** | `src/terraform.tfvars:11` |
| `sandbox-change-enablers` | Slug de equipe GitHub (revisores PRD) | **1** | `src/terraform.tfvars:12` |
| `us-east-1` | Região AWS | **2** | `src/variables.tf:117` (padrão), `src/terraform.tfvars:7` |
| `reusable-callers` | Nome do repositório de callers | **2** | `src/variables.tf:43` (padrão), `src/terraform.tfvars:9` |

**Total de referências sem placeholder: 10**

### Campos que já usam `[ENT]` / `[ent]`

| Placeholder | Localizações |
|---|---|
| `[ENT]-Sandbox` | `create-repo.yml` (opção de entrada), `terraform.tfvars` (`github_owner`) |
| `[ENT]-Core` | `create-repo.yml` e `destroy-repo.yml` (opção e etapa), `terraform.tfvars` (`callers_repo_owner`), `variables.tf` (padrão) |
| `[ENT]-Actions` | `create-repo.yml` e `destroy-repo.yml` (opção de entrada) |
| `[ent]-java-api` | `create-repo.yml` e `destroy-repo.yml` (descrição de `repository_name`) |

Não invente valores de organização ou equipe. Confirme os valores com a equipe
responsável antes de substituir placeholders.

## Secrets necessários

| Secret | Finalidade |
|---|---|
| `GH_APP_ID` | ID do GitHub App |
| `GH_APP_PRIVATE_KEY` | Chave privada PEM do GitHub App |
| `AWS_ROLE_ARN` | Role assumida via OIDC para acessar o backend S3 |

## Variáveis necessárias no repositório

| Variável | Padrão | Observações |
|---|---|---|
| `TF_VERSION` | `1.3.9` | Versão do Terraform CLI |
| `TF_STATE_BUCKET` | — | Bucket S3 para o estado Terraform |
| `TF_STATE_REGION` | — | Região AWS do bucket S3 e da tabela DynamoDB |
| `TF_STATE_LOCK_TABLE` | — | Tabela DynamoDB de lock (partition key `LockID`) |

### Estrutura do backend de estado

```text
s3://<TF_STATE_BUCKET>/
  manage-repos/
    [ENT]-Sandbox/
      my-java-api/terraform.tfstate
      my-dotnet-api/terraform.tfstate
    [ENT]-Core/
      shared-lib/terraform.tfstate
    [ENT]-Actions/
      runner-images/terraform.tfstate
```

Cada par `organization + repository_name` recebe uma chave de estado isolada.
Execuções concorrentes de repositórios diferentes não disputam a mesma chave
ou lock.

### Política de confiança OIDC da role IAM

A role em `AWS_ROLE_ARN` precisa confiar no provedor OIDC do GitHub e receber
permissões S3/DynamoDB limitadas ao bucket e à tabela de estado:

```json
{
  "Effect": "Allow",
  "Action": [
    "s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket",
    "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"
  ],
  "Resource": [
    "arn:aws:s3:::<TF_STATE_BUCKET>",
    "arn:aws:s3:::<TF_STATE_BUCKET>/*",
    "arn:aws:dynamodb:<region>:<account>:table/<TF_STATE_LOCK_TABLE>"
  ]
}
```

### Escalabilidade

O mesmo módulo e os dois workflows atendem várias organizações e repositórios:

- **Várias organizações:** cada execução de `workflow_dispatch` seleciona uma
  organização. A organização faz parte da chave S3, evitando colisões.
- **Lotes de repositórios:** um workflow wrapper pode disparar várias execuções
  em paralelo com `matrix` ou fan-out. A chave `concurrency` serializa
  execuções na mesma branch.
- **Várias equipes:** CODEOWNERS e revisores de ambiente são definidos pelas
  variáveis `reviewers_sandbox_approvers` e
  `reviewers_sandbox_change_enablers`, que podem ser substituídas por
  `TF_VAR_*`.

## Entradas (`workflow_dispatch`)

### `create-repo.yml`

| Entrada | Obrigatória | Descrição |
|---|---|---|
| `organization` | Sim | Organização de destino: `[ENT]-Sandbox`, `[ENT]-Core` ou `[ENT]-Actions` |
| `repository_name` | Sim | Nome do novo repositório |
| `language` | Sim | `dotnet`, `node`, `java` ou `python` |
| `language_version` | Sim | Ex.: `21`, `8.0`, `20` ou `3.12` |

### `destroy-repo.yml`

| Entrada | Obrigatória | Descrição |
|---|---|---|
| `organization` | Sim | Organização proprietária do repositório a remover |
| `repository_name` | Sim | Nome do repositório a remover |
