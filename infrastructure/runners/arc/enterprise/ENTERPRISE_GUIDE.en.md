# Enterprise mode — ARC deployment guide

**Language:** [Português (Brasil)](ENTERPRISE_GUIDE.md) | English

This guide describes deploying ARC to a Kubernetes cluster configured through
kubeconfig. Enterprise mode can also target a kind cluster, but local mode is
preferred for local development.

## Prerequisites

- Terraform 1.7 or later;
- kubectl 1.28 or later;
- Helm 3.12 or later;
- curl and jq;
- a valid kubeconfig with access to the target cluster.

Docker and kind are not required when the cluster is not local.

## 1. Configure `enterprise.tfvars`

From the repository root:

```sh
cp infrastructure/runners/arc/enterprise/enterprise.tfvars.example \
  infrastructure/runners/arc/enterprise/enterprise.tfvars
```

Configure `kubeconfig_path`, `kube_context`, `github_config_url`, and at least
one pool in `runner_pools`. Use only organization/repository names you are
authorized to administer.

## 2. Configure credentials

Copy the secrets template and fill it in locally:

```sh
cp infrastructure/runners/arc/enterprise/secrets.tfvars.example \
  infrastructure/runners/arc/enterprise/secrets.tfvars
```

PAT mode requires a token with the correct scope for the target. For GitHub
App authentication, set `auth_type = "app"` in `enterprise.tfvars` and provide
the App ID, installation ID, and private key in `secrets.tfvars`.

Never commit the secrets file or put real values in logs.

## 3. Deploy

Use the module Makefile and specify the mode explicitly:

```sh
make -C infrastructure/runners/arc -f arc.mk arc-plan MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-apply MODE=enterprise
```

The `arc-apply` target initializes Terraform, downloads charts, checks cluster
access, and applies the configuration.

## 4. Verify

```sh
make -C infrastructure/runners/arc -f arc.mk arc-validate MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-status MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-runners MODE=enterprise
make -C infrastructure/runners/arc -f arc.mk arc-output MODE=enterprise
```

Configure workflows with the `runs-on` label returned by `arc-output`. Runners
appear when matching jobs are dispatched.

## Troubleshooting

| Symptom | Likely cause | Action |
|---|---|---|
| Kubeconfig not found | Invalid `kubeconfig_path` | Correct the path or set `KUBECONFIG` |
| `401 Bad credentials` | Revoked token or incorrect scopes | Update `enterprise/secrets.tfvars` and re-apply |
| `404` during runner registration | Incorrect URL or App permissions | Check `github_config_url` and App installation |
| No runner available | Job uses another label or has not started | Compare `runs-on` with `arc-output` |
| Controller has no runner scale set | Authentication or reconciliation failure | Inspect `arc-logs` and `arc-validate` |

## Credential changes

Update `enterprise/secrets.tfvars`, run `arc-apply` with
`MODE=enterprise`, and verify with `arc-validate`.
