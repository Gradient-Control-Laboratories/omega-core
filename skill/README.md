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
attaches both to the tag's GitHub release, and the plugin's again as `omega-plugin.zip`, a name with no version,
which the marketplace installs. The plugin carries [`plugin/README.md`](plugin/README.md), the repository's
`LICENSE` and [`plugin/icon.png`](plugin/icon.png) at its root, and its author, license and repository in
`plugin.json`, as the plugin directory asks (`-plugin-readme`, `-license` and `-plugin-icon` name the files). The icon
is the Omega mark of the viewer's favicon, [`examples/viewer/favicon.svg`](../examples/viewer/favicon.svg), drawn at
1024 pixels with a transparent background. Both zips hold the wheel's licence texts, in `licenses/` beside the
programs: the terms of everything linked into them. To build them locally:

```sh
go run ./tool/skillzip -wheel dist/omega_core-VERSION-py3-none-manylinux_2_28_x86_64.whl
```

They are written to `dist/` (`-dir` picks another folder). `-smoke` also runs the skill with no `gsl` on PATH, but
only on Linux x86_64. `skillzip` refuses a skill the surfaces would refuse:

- a name that isn't lowercase letters, digits and hyphens, at most 64 characters, without "claude" or "anthropic";
- a description over 200 characters, claude.ai's limit;
- more than 30 MB unpacked, the API's limit;
- a plugin README under 40 words, or an icon that is not a square PNG of 512 to 2048 pixels under 2 MB, which the
  plugin directory refuses.

## Installing it

- **claude.ai**: in Settings, turn on code execution ("Create and edit files"). Then upload
  `omega-plugin-VERSION.zip` under Plugins → Add → Upload plugin. The plugin also reaches Claude Code sessions on
  the same account. Plugins → Add → Add marketplace does not work for this repository: tried on 2026-12-22 with its
  URL, it read the marketplace and reported "1 plugin failed validation", with no reason given. The likely cause is
  that the marketplace's one plugin is a zip (an `archive` source), which Claude Code accepts and claude.ai's
  documentation does not list. Upload the zip there.
- **Claude API**: upload `gsl-skill-VERSION.zip` itself (`ant skills create --file gsl-skill-VERSION.zip`).
  Sending its files one by one flattens the folders. Then name the skill in a request's `container.skills`,
  together with the code execution tool.
- **Claude Code**: add this repository as a marketplace and install the plugin, where the skill is `omega:gsl`:

  ```
  /plugin marketplace add Gradient-Control-Laboratories/omega-core
  /plugin install omega@omega-core
  ```

  [`.claude-plugin/marketplace.json`](../.claude-plugin/marketplace.json) lists the plugin and installs the latest
  release's `omega-plugin.zip`.
- **Claude Code** without a marketplace or claude.ai: unpack `gsl-skill-VERSION.zip` into `~/.claude/skills/`,
  where the skill is `gsl`.

Outside a Linux x86_64 machine, `scripts/gsl` runs the `gsl` on PATH when its version matches the skill's.
Otherwise it says which `pip install omega-core==VERSION` to run.

## Publishing it

A release publishes the skill and the plugin: the publish job attaches `gsl-skill-VERSION.zip`,
`omega-plugin-VERSION.zip` and `omega-plugin.zip` to the tag's GitHub release, and the marketplace installs the last
of them, so a Claude Code user gets the new version once the release exists. Merge a change to the plugin before the
release that is to carry it, because the marketplace is live from main and its zip exists only on a release.

Before a release, check the plugin's structure against the plugin directory's profile:

```sh
go run ./tool/skillzip -wheel dist/omega_core-VERSION-py3-none-manylinux_2_28_x86_64.whl
unzip -q dist/omega-plugin-VERSION.zip -d dist/plugin
claude plugin validate dist/plugin/omega --profile directory --strict
```

Listing the plugin in Anthropic's plugin directory is a separate step that only an account owner can take, and it is
not done. The directory's submission form (claude.ai/directory/manage) reads a plugin from a folder in a GitHub
repository, not from a zip, and its documentation says a compiled executable in that folder is held for a reviewer
and that readable source is expected. This plugin's programs are built into it at each release and are in no
repository folder, so there is nothing to point the form at yet. The `claude plugin validate` above checks structure
only: the directory also runs a safety scan and a review that it does not.
