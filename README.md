# 💤 My LazyVim

A starter template for [LazyVim](https://github.com/LazyVim/LazyVim).
Refer to the [documentation](https://lazyvim.github.io/installation) to get started.

Contains my lazyvim configuration.

lazyvim.json is placed in the gitignore for now, as I'm still experimenting
with the plugin list on different machines.

A lot of omarchy customization plugins are also placed in the gitignore:

- lazyvim.json
- lua/plugins/all-themes.lua
- lua/plugins/disable-news-alert.lua
- lua/plugins/omarchy-theme-hotreload.lua
- lua/plugins/snacks-animated-scrolling-off.lua
- lua/plugins/theme.lua
- plugin/after/transparency.lua

## Tests

Specs for `lua/util` live in `tests/` (`*_spec.lua`, [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) busted).
They run headless against `tests/minimal_init.lua`: this config's `lua/` plus plenary from the lazy dir, nothing else.

```sh
scripts/run-tests.sh                              # all specs
scripts/run-tests.sh tests/util/multikey_spec.lua # one file (or a directory)
```

Exits non-zero when any spec fails.
