# The gsl Agent Skill

[`gsl/`](gsl/) is an Agent Skill that teaches Claude to model in GSL. It carries omega-core's Linux x86_64 `gsl` and
`compile`, so it runs in the code execution sandboxes of claude.ai and the Claude API with nothing installed and no
network. Claude checks a design, renders stills, writes a live WebGPU viewer page with a slider for each `@range`
value, meshes, and answers `gsl eval` queries. The language reference comes from the bundled `gsl skill`, so it
always matches the compiler.

## Building it

The skill is built from a manylinux x86_64 wheel, in two zips holding the same files:

- `omega-plugin-VERSION.zip` is the `omega` plugin, for claude.ai and Claude Code. There the skill is `omega:gsl`.
- `gsl-skill-VERSION.zip` is the bare skill, for the Claude API, which takes skills and not plugins.

The Linux x86_64 wheel workflow builds both and runs the skill on every pull request and push to main. Each release
attaches both to the tag's GitHub release. To build them locally:

```sh
go run ./tool/skillzip -wheel dist/omega_core-VERSION-py3-none-manylinux_2_28_x86_64.whl
```

They are written to `dist/` (`-dir` picks another folder). `-smoke` also runs the skill with no `gsl` on PATH, but
only on Linux x86_64. `skillzip` refuses a skill the surfaces would refuse:

- a name that isn't lowercase letters, digits and hyphens, at most 64 characters, without "claude" or "anthropic";
- a description over 200 characters, claude.ai's limit;
- more than 30 MB unpacked, the API's limit.

## Installing it

- **claude.ai**: in Settings, turn on code execution ("Create and edit files"). Then upload
  `omega-plugin-VERSION.zip` under Plugins → Add → Upload plugin. The plugin also reaches Claude Code sessions on
  the same account.
- **Claude API**: upload `gsl-skill-VERSION.zip` itself (`ant skills create --file gsl-skill-VERSION.zip`).
  Sending its files one by one flattens the folders. Then name the skill in a request's `container.skills`,
  together with the code execution tool.
- **Claude Code** without claude.ai: unpack `gsl-skill-VERSION.zip` into `~/.claude/skills/`, where the skill is
  `gsl`.

Outside a Linux x86_64 machine, `scripts/gsl` runs the `gsl` on PATH when its version matches the skill's.
Otherwise it says which `pip install omega-core==VERSION` to run.
