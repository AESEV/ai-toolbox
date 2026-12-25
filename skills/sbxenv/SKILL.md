---
name: sbxenv
description: Create or update a project's sbxenv.yaml, the Docker Sandboxes environment file. Use when the user wants to set up a project for `sbx env`, add or remove a kit, or bump kit versions.
---

# sbxenv.yaml

`sbxenv.yaml` in the project root declares one sandbox: its agent, kits,
workspace and credential bindings. If the file exists, follow **Update**,
otherwise **Create**. Finish both with **Check**.

Decoding is strict: one unknown key makes `sbx` reject the file. For anything
beyond the template's keys, read
[Docker's field reference](https://github.com/docker/sandbox-kit-spec/blob/main/skills/sbxenv/REFERENCE.md)
first.

## Kits

An environment has one agent and any number of these kits:

| Kit | Add it when |
|---|---|
| `ghcr.io/aesev/ai-toolbox/devenv` | the project has a `devenv.nix`, or the user wants Nix |
| `ghcr.io/aesev/ai-toolbox/network-allow` | the agent needs package or image downloads from Docker, GitHub, PyPI or npm. It opens all of these hosts, so name them when you propose it. |
| `ghcr.io/aesev/ai-toolbox/claude-no-attribution` | the agent is `claude` and the user doesn't want it named in commits and pull requests |
| `docker.io/sbx/git-identity` | the agent commits |
| `docker.io/sbx/github-cli` | the project is on GitHub. Needs the `github` binding from the template. |

Other kits: [Docker Hub](https://hub.docker.com/u/sbx), or a local folder
written as `./path`.

**Versions** come from the registry, looked up in this run:

```bash
python3 -I <skill-dir>/scripts/newest.py <ref> [<ref> ...]
```

Write the `suggested` reference it prints. If a lookup fails, show the user the
error and leave that kit's version as it is, or as a placeholder in a new file.

## Create

1. **Template.** Copy
   [sbxenv.example.yaml](https://raw.githubusercontent.com/AESEV/ai-toolbox/main/sbx/sbxenv.example.yaml)
   (in the ai-toolbox repository: `sbx/sbxenv.example.yaml`).
2. **Propose.** Read the project's manifests and Git remote. Show the user the
   sandbox name, the agent, clone or direct workspace, and each kit with the
   reason for it. Done when the user has confirmed the list.
3. **Write.** Fill in every placeholder. Remove the kits that weren't chosen,
   together with their bindings and comments.

Clone mode (`clone: true`) gives the agent a private copy, and its commits must
be fetched or pushed. It needs a Git repository that is not a worktree. Direct
mode (`workspace: .`) edits the user's files.

## Update

1. **Look up** every registry reference under `kits:` in one `newest.py` call.
   Skip local folders and `git+` sources.
2. **Propose** a table: kit, current, suggested. Point out each `majorChange`,
   and each `0.x` kit whose minor version changes: both may break something.
   For a moving tag such as `latest`, offer the fixed version. Done when every
   kit in the file has a row and the user has chosen the changes.
3. **Edit in place.** Change the accepted lines only; comments and order stay.
   A kit that is added or removed takes its binding with it.

By default the file is mounted read-only in direct mode, because it decides what
runs on the host. If writing fails, give the user the diff to apply there.

## Check

- The YAML parses, and no `<...>` placeholder is left except for a failed lookup.
- Every kit that needs a credential has a binding. Secret values stay out of the
  file: it gets committed.
- `args:` are only set if the kit declares them without `buildArg`. Build
  arguments, such as `nixVersion` of `devenv`, are fixed in published kits.

`sbx` runs on the host, so give the user the steps that apply:

```bash
# Once, for kits from ghcr.io/aesev. Replaces the list: keep other entries.
sbx settings set kit.allowedSources '["docker.io/","dhi.io/","ghcr.io/aesev/ai-toolbox/"]'
# Once, for github-cli
sbx secret set github -t "$(gh auth token)"
# Preview, then start
sbx env plan
sbx env run
```

An existing sandbox keeps the kits it was created with. New versions need
`sbx env rm` first, which deletes the sandbox: in clone mode, have the user
fetch or push its commits before that.
