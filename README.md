![nvim config](extras/thumbnail.png)

My Neovim setup for C, C++, Rust and Vulkan shaders: one key builds and debugs,
one style for every language, and nothing that needs a `:command`.

## Install

Needs Neovim 0.12+, git, a C compiler, `ripgrep`, `tree-sitter-cli`, `cmake`,
`ninja` and a Nerd Font. Recommended from the system's packages: `clang`
(clangd, clang-format and clang-tidy in one version), `glslang`, `lazygit`, `nodejs`.

```sh
git clone https://github.com/snytex/nvim-config-files ~/.config/nvim
cd ~/.config/nvim/extras
ln -s "$PWD/.clang-format" "$PWD/.clang-tidy" ~/
mkdir -p ~/.config/{clangd,rustfmt}
ln -s "$PWD/clangd-config.yaml" ~/.config/clangd/config.yaml
ln -s "$PWD/rustfmt.toml" ~/.config/rustfmt/rustfmt.toml
nvim
```

Plugins, language servers, formatters and the debugger install themselves on the
first start. The links make clangd, `cargo fmt` and the command line use the same
style as the editor.

## Keys

**Press <kbd>Space</kbd> and wait** to see what is there, or **<kbd>F1</kbd>** to search every shortcut.

| | |
|---|---|
| <kbd>F5</kbd> | Build, then debug. While debugging: continue |
| <kbd>Ctrl</kbd> <kbd>F5</kbd> | Build and run without the debugger |
| <kbd>Shift</kbd> <kbd>F5</kbd> | Stop |
| <kbd>F7</kbd> | Build; errors open in a list |
| <kbd>F9</kbd> | Breakpoint on / off |
| <kbd>F10</kbd> <kbd>F11</kbd> <kbd>F12</kbd> | Next line, into the call, out of it |
| <kbd>K</kbd> | Documentation. While debugging: the value |
| <kbd>F8</kbd> / <kbd>Shift</kbd> <kbd>F8</kbd> | Next / previous problem |
| <kbd>F2</kbd> | Rename everywhere |
| <kbd>F4</kbd> | Terminal |
| <kbd>Alt</kbd> <kbd>o</kbd> | Switch between header and source |
| `gd` `gr` `gI` | Definition, all uses, implementation |
| <kbd>Space</kbd> `sf` / `sg` | Find a file / text in the project |
| <kbd>Space</kbd> `sR` | Replace in the whole project |
| <kbd>Space</kbd> `ca` / `cf` | Fixes here / fix this line |
| <kbd>Space</kbd> `gg` | Git (lazygit) |
| <kbd>Space</kbd> `m…` | Program arguments, Debug / Release / Sanitizers, which program to start |
| <kbd>Space</kbd> `p` | Open a project from `~/Projects` |

F5 works in CMake, Cargo and Makefile projects and in single `.c`, `.cpp` and `.rs` files.

## Style

4 spaces, braces on the same line, 120 columns, comments wrapped at 80, in every
language, while typing and on save. JSON, YAML, HTML and the like use 2. The
numbers are in `lua/core/style.lua`. A project's own `.clang-format`,
`rustfmt.toml`, `.editorconfig` and so on always wins. <kbd>Space</kbd> `uf` turns
formatting on save off and on.

## Where things are

| | |
|---|---|
| `lua/core/keymaps.lua` | General keys. Keys of a plugin are in its own file |
| `lua/core/style.lua` | Indentation and line length for all languages |
| `lua/core/tools.lua` | Language servers, formatters and debuggers to install |
| `lua/core/build.lua`, `lua/core/build/` | Build, run and debug |
| `lua/plugins/` | One file per plugin |
| `extras/` | Style files for the tools outside of Neovim |
