-- Init file of the Nvim under test (started by tests/sut.lua).
-- absolute paths: the tests change the cwd
local root = vim.fs.abspath(".")
vim.opt.rtp:prepend(root)
vim.opt.rtp:prepend(assert(vim.env.TELESCOPE_PATH))
if vim.env.PLENARY_PATH then
  vim.opt.rtp:prepend(vim.env.PLENARY_PATH)
end
-- for require("tests.picker_helpers") in code run by the specs
package.path = root .. "/?.lua;" .. package.path
vim.o.showmode = false
vim.o.swapfile = false
vim.o.columns = 200
vim.o.lines = 50
vim.cmd.runtime({ "plugin/telescope.lua", bang = true })
