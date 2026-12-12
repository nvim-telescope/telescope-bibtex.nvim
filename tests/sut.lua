-- Starts the Nvim under test ($NVIM_PRG, see Makefile) for the specs; the specs talk to it with
-- `exec_lua()`, `api` and `fn` from test/functional/testnvim.lua.
local t = require("test.testutil")
local n = require("test.functional.testnvim")()

local M = {}

--- Start a fresh Nvim under test (telescope-bibtex keeps its state in the loaded modules).
function M.clear()
  n.clear({
    merge = false,
    args = { "--clean", "-u", "tests/minimal_init.lua", "--embed", "--headless" },
  })
end

--- Start the Nvim under test before the first test of the current spec file.
function M.setup()
  t.setup(M.clear)
end

--- Start a fresh Nvim under test before each test of the current spec file.
function M.setup_each()
  t.before_each(M.clear)
end

return M
