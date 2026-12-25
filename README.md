# ai-toolbox

Kits for [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/), published
as images for `linux/amd64`.

| Kit | Image | What it adds |
|---|---|---|
| [claude-no-attribution](sbx/kits/claude-no-attribution) | `ghcr.io/aesev/ai-toolbox/claude-no-attribution` | Keeps Claude Code from naming itself in commits and pull requests |
| [devenv](sbx/kits/devenv) | `ghcr.io/aesev/ai-toolbox/devenv` | Single-user Nix with devenv, loaded automatically through direnv |
| [network-allow](sbx/kits/network-allow) | `ghcr.io/aesev/ai-toolbox/network-allow` | Firewall exceptions for Docker, GitHub, PyPI and npm |

## Use a kit

You need `sbx` 0.45 or later. By default it only accepts kits from `docker.io`
and `dhi.io`, so allow this repository once. The command replaces the whole
list; include any other sources you have added:

```bash
sbx settings set kit.allowedSources '["docker.io/","dhi.io/","ghcr.io/aesev/ai-toolbox/"]'
```

Then add a kit when creating a sandbox. The available versions are listed under
[Releases](https://github.com/AESEV/ai-toolbox/releases).

```bash
sbx run claude --kit ghcr.io/aesev/ai-toolbox/devenv:0.1.0
```

To set up a whole project, copy
[sbx/sbxenv.example.yaml](sbx/sbxenv.example.yaml) to its root as
`sbxenv.yaml` and fill in the placeholders.

| Tag | Moves to |
|---|---|
| `1.2.3` | never moves |
| `1.2` | new `1.2.x` releases |
| `1` | new `1.x.y` releases; doesn't exist for `0.x`, where any minor release may break something |

### Let an agent do it

The [sbxenv skill](skills/sbxenv/SKILL.md) creates a project's `sbxenv.yaml` or
updates its kit versions.

### Verify the signature

The release workflow signs every image:

```bash
sbx kit verify ghcr.io/aesev/ai-toolbox/devenv:0.1.0 \
  --certificate-identity https://github.com/AESEV/ai-toolbox/.github/workflows/release.yaml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Releases

Every push to `main` releases the kits that need it. The version follows from
the [conventional commits](https://www.conventionalcommits.org/) that changed
files in the kit's folder since its last release. The commit scope has no
influence.

| Commit | From `0.1.0` | From `1.1.0` |
|---|---|---|
| `fix:` | `0.1.1` | `1.1.1` |
| `feat:` | `0.2.0` | `1.2.0` |
| `feat!:` or `BREAKING CHANGE:` | `0.2.0` | `2.0.0` |
| anything else | no release | no release |

- Each release gets a Git tag such as `devenv/0.1.0` and a GitHub release with
  its changelog. Don't create these tags by hand: the image wouldn't be built.
- Merge pull requests by rebasing. Squashing replaces the checked commit
  messages, and `main` requires a linear history.
- If a release fails, run the **Release kits** workflow again. The Git tag is
  created last, so an unfinished version is retried.

### Add a kit

1. Create `sbx/kits/<kit>/<kit>.yaml`.
2. Add the folder to `cog.toml`.
3. Merge to `main`. The first release is `0.1.0`.
4. Make the new package public in its settings on GitHub; packages start out
   private.

## License

[MIT](LICENSE). The software that a kit installs has its own licenses.
