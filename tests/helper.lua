-- Loaded by the Nvim test harness (`--helper`, see Makefile) before running the specs.
-- The specs run their code in a separate Nvim, the Nvim under test ($NVIM_PRG), see tests/sut.lua.

-- The Makefile passes paths relative to the repo; the Nvim under test inherits the environment.
local function abspath(var)
  local value = vim.env[var]
  vim.env[var] = value and value ~= "" and vim.fs.abspath(value) or nil
end
vim.env.NVIM_PRG = assert(vim.env.NVIM_PRG, "NVIM_PRG: the Nvim under test")
abspath("NVIM_PRG")
abspath("NVIM_LOG_FILE")
vim.env.TELESCOPE_PATH = assert(vim.env.TELESCOPE_PATH, "TELESCOPE_PATH: telescope.nvim checkout")
abspath("TELESCOPE_PATH")
abspath("PLENARY_PATH")
-- The Nvim under test loads the handler of `exec_lua()` (`test.functional.testnvim.exec_lua`) from the host.
local harness = assert(package.searchpath("test.harness", package.path))
vim.env.LUA_PATH = vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(harness))) .. "/?.lua;;"

-- Keep the RPC client and its session state loaded across spec files.
require("test.functional.testnvim")()

-- Don't let the Nvim under test inherit the runtime files of the Nvim running the harness.
vim.env.VIMRUNTIME = nil
vim.env.VIM = nil
