# Python Sample

Minimal Python sample used by the Panoptes monorepo CI.

## Local commands

```bash
python -m pip install -e .
python -m pip install pytest
pytest -q
```

## Run workflow with Act

```bash
act push -W projects/python/workflows/build.yml
```
