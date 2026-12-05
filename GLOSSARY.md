# Scalable git branching tools

Git commands that record and maintain the dependencies between branches, following the [scalable git branching model](https://dekrey.net/articles/scalable-git-branching-model-revisited/).

## Language

**Dependency**:
A branch whose work another branch builds on and receives merges from.
_Avoid_: upstream, parent, base

**Dependant**:
A branch that builds on another branch; the reverse of a **Dependency**.
_Avoid_: downstream, child, dependent

**Tracking branch**:
The remote branch that a local branch pulls from and pushes to, such as `origin/feature/a` for `feature/a`. Git calls this the branch's "upstream"; that word means this here, never a **Dependency**.
_Avoid_: upstream (except where git's own commands and options require it)
