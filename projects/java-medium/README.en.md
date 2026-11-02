# Java medium-complexity sample

**Language:** [Português (Brasil)](README.md) | English

A medium-complexity Java project used by the Tessera CI pipeline. It extends
the minimal `java` sample with two service classes:

- `UserService`: in-memory user registry (create, find, list, rename, delete,
  and count).
- `MathService`: utility functions (factorial, primality check, clamp, GCD,
  and Fibonacci sequence).

## Build and test locally

```sh
mvn -B -ntp verify
```

## Run the workflow with Act

```sh
act workflow_dispatch \
  -W projects/java-medium/.github/workflows/local-deploy-dev.yml \
  --var-file projects/java-medium/repo.env
```
