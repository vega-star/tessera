# Java sample

**Language:** [Português (Brasil)](README.md) | English

A minimal Java and Maven project used by the Tessera CI pipeline.

## Build and test locally

```sh
mvn -B -ntp verify
```

## Run the workflow with Act

```sh
act workflow_dispatch \
  -W projects/java/.github/workflows/local-deploy-dev.yml \
  --var-file projects/java/repo.env
```
