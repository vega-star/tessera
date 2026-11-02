# Self Update

**Language:** [Português (Brasil)](README.md) | English

This action is intended for a GitHub Enterprise environment. It does not work
locally without adjustments for each enterprise, such as replacing `[ENT]`
with the entity name, `[ORG]` with the organization, and `[REPO]` with the
repository.

It also requires a GitHub App configured with read/write access to the
repository and permission to create and manage workflow runs. Store the App's
private key as an organization- or enterprise-level secret and pass its token
to the action as a secret.
