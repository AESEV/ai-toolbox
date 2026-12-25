## Kits

Add every new kit in `sbx/kits/` to both environment files, with a comment saying what it does:

- `sbxenv.yaml`: as a local folder, `./sbx/kits/<kit>`
- `sbx/sbxenv.example.yaml`: as the published image, `ghcr.io/aesev/ai-toolbox/<kit>:<<kit>-version>`

The other steps are under "Add a kit" in `README.md`.

## Agent skills

### Issue tracker

Issues and specs live as local markdown files under `.scratch/<feature>/`. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
