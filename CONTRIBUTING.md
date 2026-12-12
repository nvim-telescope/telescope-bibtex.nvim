# Contributing

## Linting

```sh
make lint            # emmylua_check (against the annotations of telescope.nvim `next`)
stylua --check .     # formatting
```

CI runs both on every push and pull request.

## Tests

```sh
make test                                              # all tests
make test TEST_FILE=tests/automated/utils_spec.lua     # one file (or a directory)
make test NVIM_VERSION=<tag>                           # against another Neovim release (e.g. stable)
make test TELESCOPE_REF=master                         # against another telescope.nvim branch
```

CI runs the tests on Linux, macOS and Windows, with Neovim stable and nightly and telescope.nvim
`master` (with plenary.nvim) and `next`.

The tests use Neovim's own test harness (the one for its functional tests), as in
[telescope.nvim](https://github.com/nvim-telescope/telescope.nvim/blob/next/CONTRIBUTING.md#tests):

- The **host** Neovim (`NVIM_HOST_VERSION` in the `Makefile`) runs the test runner and the spec
  files: `describe`/`it` blocks, hooks and assertions all run here.
- The **Nvim under test** (`NVIM_VERSION`) runs telescope and this extension, with `--clean` and
  `tests/minimal_init.lua` (only telescope, plenary for telescope `master`, and this plugin on the
  runtimepath). `sut.setup()` at the top of a spec file starts one for the whole file;
  `sut.setup_each()` starts a fresh one for each test, which the picker tests need because the
  extension keeps its configuration and the found files in module state.

The spec talks to the Nvim under test through `exec_lua()`, `api` and `fn` from
`test/functional/testnvim.lua`. `exec_lua(function() ... end)` runs the function in the Nvim under
test and returns its result; upvalues, arguments and return values must be plain data.

Specs live in `tests/automated/` and end in `_spec.lua`. `tests/picker_helpers.lua` (loaded in the
Nvim under test) opens the picker in `tests/fixtures/`, types into the prompt, waits for the
results and presses keys.
