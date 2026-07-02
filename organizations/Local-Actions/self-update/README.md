# Self Update

Intended to be used directly on GitHub Enterprise environment. Does **not** work locally and require adjustments to each enterprise. e.g.: [ENT] as Entity name, [ORG] as Organization name, [REPO] as Repository name, etc.

Also requires a configured GitHub App with permissions to read and write on the repository, and to create and manage workflow runs. The app's private key should be stored as a secret in the organization/enterprise level, and its token should be passed as an input to the workflow (still as secret).