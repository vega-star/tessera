# Local mode — ARC deployment guide

**Language:** [Português (Brasil)](LOCAL_GUIDE.md) | English

This guide describes deploying ARC to the kind cluster created under
`infrastructure/clusters/local/`. `MODE=local` is the default.

## Prerequisites

- Terraform 1.7 or later;
- kubectl 1.28 or later;
- Helm 3.12 or later;
- kind 0.24 or later;
- Docker 20.10 or later;
- curl and jq;
- a running kind cluster (`make apply` from the Tessera root).

## 1. Configure local files

From the repository root:

```sh
cp infrastructure/runners/arc/local/local.tfvars.example \
  infrastructure/runners/arc/local/local.tfvars
cp infrastructure/runners/arc/local/secrets.tfvars.example \
  infrastructure/runners/arc/local/secrets.tfvars
```

Review `local/local.tfvars`, especially `github_config_url`, `arc_namespace`,
and `runner_pools`. Fill in `local/secrets.tfvars` with a PAT or GitHub App
credentials. Do not commit these files.

## 2. Deploy

```sh
make arc-setup
```

This target downloads the charts, prepares the controller image for kind, and
runs `terraform apply`. To run the steps separately:

```sh
make arc-pull-charts
make arc-load-images
make arc-apply
```

These root Makefile targets use `MODE=local`.

## 3. Verify

```sh
make arc-validate
make arc-status
make arc-runners
make arc-logs
make arc-output
```

Use the `runner_scale_set_name` value shown by `make arc-output` in workflow
`runs-on` values. The default label is in
`infrastructure/runners/arc/local/local.tfvars.example`.

## Controller image loading

Before Terraform applies the chart, the controller image must be available in
kind's containerd. `arc-load-images` attempts to download and load the image;
the scripts under `infrastructure/runners/arc/scripts/` provide fallback
methods.

## Troubleshooting

| Symptom | Likely cause | Action |
|---|---|---|
| kind cluster unavailable | The cluster has not been started | Run `make apply` from the root |
| `ImagePullBackOff` | Image not loaded into kind | Run `make arc-load-images` |
| `401 Bad credentials` | Token missing, invalid, or missing scopes | Update `local/secrets.tfvars` and re-apply |
| `404` during runner registration | Incorrect `github_config_url` | Check the URL and App permissions |
| Listener does not start | Authentication or configuration failure | Run `make arc-validate` and inspect `make arc-logs` |

## Remove

```sh
make arc-destroy
```

This removes the ARC releases but keeps the kind cluster. To remove the
cluster as well, review the resources and run `make cluster-delete`.
