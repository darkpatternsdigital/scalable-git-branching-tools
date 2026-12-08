# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## Before exploring, read these

- **`GLOSSARY.md`** at the repo root.
- **`adr/`** at the repo root: read ADRs that touch the area you're about to work in.

If any of these files don't exist, **proceed silently**. Don't flag their absence; don't suggest creating them upfront. The `/domain-modeling` skill (reached via `/grill-with-docs` and `/improve-codebase-architecture`) creates them lazily when terms or decisions actually get resolved.

## File structure

This is a single-context repo:

```
/
├── GLOSSARY.md
├── adr/
│   ├── 01-principles.md
│   └── 02-code-organization.md
└── ...
```

New ADRs go in `adr/` and follow the existing naming: a two-digit sequence number and a kebab-case title, e.g. `03-short-title.md`.

## Writing ADRs

An ADR states only the goal, the decision and the alternatives considered. Write the decision as standing rules, so the ADR stays accurate once the codebase fully adopts it. Leave out:

- how the code works today, or what the decision changes ("X calls git directly today", "output is unchanged");
- transitional notes ("keeps working until converted");
- issue and pull request references.

Put migration details in the issues and pull requests that carry out the decision.

## Use the glossary's vocabulary

When your output names a domain concept (in an issue title, a refactor proposal, a hypothesis, a test name), use the term as defined in `GLOSSARY.md`. Don't drift to synonyms the glossary explicitly avoids.

If the concept you need isn't in the glossary yet, that's a signal: either you're inventing language the project doesn't use (reconsider) or there's a real gap (note it for `/domain-modeling`).

## Flag ADR conflicts

If your output contradicts an existing ADR, surface it explicitly rather than silently overriding:

> _Contradicts ADR-02 (code organization), but worth reopening because…_
