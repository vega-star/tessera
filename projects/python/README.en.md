# Python sample

**Language:** [Português (Brasil)](README.md) | English

A minimal Python project used by the Tessera CI pipeline.

## Build and test locally

```sh
python3 -m pip install -e .
python3 -m pip install pytest
pytest -q
```

## Run the workflow with Act

```sh
act workflow_dispatch \
  -W projects/python/.github/workflows/local-deploy-dev.yml \
  --var-file projects/python/repo.env
```
