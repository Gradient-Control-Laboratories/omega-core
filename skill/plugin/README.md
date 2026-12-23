# omega: GSL for Claude

The omega plugin teaches Claude to model parts in GSL, omega-core's geometry language, where a design is an implicit
distance field in one `.gsl` file. It holds one skill, `omega:gsl`.

With it Claude can check a design, render stills of it, write a live WebGPU viewer page (an orbit camera and a slider
for each `@range` value), mesh it to STL, and answer questions about the field with `gsl eval`: its values, bounds,
volume and certified claims. The language reference comes from the bundled `gsl skill`, so it always matches the
compiler.

## Setup

- **claude.ai**: turn on code execution ("Create and edit files") in Settings. The plugin carries the Linux x86_64
  `gsl` and `compile` programs, so nothing else is installed and nothing needs the network.
- **Claude Code**: add the marketplace and install the plugin:

  ```
  /plugin marketplace add Gradient-Control-Laboratories/omega-core
  /plugin install omega@omega-core
  ```

  On Linux x86_64 the bundled programs run as they are. On another machine the skill's `scripts/gsl` runs the `gsl`
  on `PATH` when it is the same version, and otherwise says which `pip install omega-core==VERSION` to run.

## More

The source, the language reference and the issue tracker are at
<https://github.com/Gradient-Control-Laboratories/omega-core>. omega-core is MIT licensed; the licence is in this
folder as `LICENSE`.
