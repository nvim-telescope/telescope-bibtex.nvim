-- Helpers for picker tests, loaded in the Nvim under test (from `exec_lua()` chunks of the specs).
local action_state = require("telescope.actions.state")

local M = {}

local fixtures = vim.fs.abspath("tests/fixtures")

--- Change to the fixtures directory and edit `file` in it (an empty buffer with filetype `file` if it
--- has no extension, e.g. "tex").
---@param file? string
function M.edit(file)
  vim.cmd.cd(fixtures)
  if file and file:find("%.") then
    vim.cmd.edit(file)
  else
    vim.cmd.enew()
    vim.bo.filetype = file or ""
  end
end

--- Set up telescope with `config` as the bibtex extension config and load the extension.
---@param config? table
function M.setup(config)
  local telescope = require("telescope")
  telescope.setup({ extensions = { bibtex = config or {} } })
  telescope.load_extension("bibtex")
end

--- Wait until the current picker has `count` results.
function M.wait_for(picker, count)
  return vim.wait(5000, function()
    return picker.manager and picker.manager:num_results() == count
  end, 10)
end

--- Open the bibtex picker with `opts`, wait until it shows `count` results and return it.
---@param opts? table
---@param count integer
function M.picker(opts, count)
  require("telescope").extensions.bibtex.bibtex(opts)
  local picker = action_state.get_current_picker(vim.api.nvim_get_current_buf())
  assert(M.wait_for(picker, count), "expected " .. count .. " results")
  return picker
end

--- Type `text` into the prompt and wait until the picker shows `count` results.
function M.type(picker, text, count)
  picker:set_prompt(text)
  assert(M.wait_for(picker, count), "expected " .. count .. " results")
end

--- The citation keys of the results, sorted.
function M.keys(picker)
  local keys = {}
  for entry in picker.manager:iter() do
    keys[#keys + 1] = entry.id.name
  end
  table.sort(keys)
  return keys
end

--- Press `keys` in the prompt (insert mode) and wait until telescope has closed.
function M.press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false)
  vim.wait(1000, function()
    return vim.bo.filetype ~= "TelescopePrompt"
  end, 10)
  vim.cmd.stopinsert()
end

--- The lines of the current buffer.
function M.lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

return M
