# Java Medium Sample

Medium-complexity Java project used by the Panoptes monorepo CI.

Extends the minimal `java` project with two service classes:

- `UserService` — in-memory user registry (create, find, list, rename, delete, count)
- `MathService` — pure utility functions (factorial, isPrime, clamp, gcd, fibonacci)

## Local commands

```bash
mvn -B -ntp verify
```

## Run workflow with Act

```bash
act push -W projects/java-medium/.github/workflows/local-deploy-dev.yml \
         --var-file projects/java-medium/repo.env
```
