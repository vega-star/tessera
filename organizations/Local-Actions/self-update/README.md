# Self Update

**Idioma:** Português (Brasil) | [English](README.en.md)

Action destinada a um ambiente GitHub Enterprise. Ela não funciona localmente
sem ajustes para cada empresa, como a substituição de `[ENT]` pelo nome da
entidade, `[ORG]` pela organização e `[REPO]` pelo repositório.

Também requer um GitHub App configurado com permissões para ler e gravar no
repositório e criar e gerenciar execuções de workflows. Armazene a chave
privada do App como secret no nível da organização ou enterprise e passe o
token à action como secret.
