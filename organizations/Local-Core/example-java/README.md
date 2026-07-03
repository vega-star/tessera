# Java Sample

Minimal Maven/Java sample used by the Panoptes monorepo CI.

## Local commands

```bash
mvn -B -ntp verify
```

## Run workflow with Act

```bash
act push -W projects/java/workflows/build.yml
```
