local actions = require("telescope.actions")
local utils = require("telescope-bibtex.utils")
local action_state = require("telescope.actions.state")
local pickers = require("telescope.pickers")
local finders = require("telescope.finders")
local previewers = require("telescope.previewers")
local conf = require("telescope.config").values

--- Field of the selected bibtex entry, or nil if nothing is selected
---@param field "name"|"content"
local function selected(field)
  local selection = action_state.get_selected_entry()
  return selection and selection.id[field]
end

--- Insert `lines` at the cursor of the window telescope returned to: before the cursor and staying
--- in Insert mode if the picker was used in Insert mode, else after the cursor (like `p`).
---@param lines string[]
local function put(lines)
  if vim.api.nvim_get_mode().mode == "i" then
    vim.api.nvim_put(lines, "", false, true)
    vim.api.nvim_feedkeys("a", "n", true)
  else
    vim.api.nvim_put(lines, "", true, true)
  end
end

return {
  key_append = function(format_string)
    return function(prompt_bufnr)
      local name = selected("name")
      if not name then
        return
      end
      actions.close(prompt_bufnr)
      put({ string.format(format_string, name) })
    end
  end,

  entry_append = function(prompt_bufnr)
    ---@type string[]?
    local entry = selected("content")
    if not entry then
      return
    end
    actions.close(prompt_bufnr)
    put(entry)
  end,

  citation_append = function(citation_format, opts)
    return function(prompt_bufnr)
      local entry = selected("content")
      if not entry then
        return
      end
      actions.close(prompt_bufnr)
      put({ utils.format_citation(entry, citation_format, opts) })
    end
  end,

  field_append = function(opts)
    opts = opts or {}
    return function(prompt_bufnr)
      local entry = selected("content")
      if not entry then
        return
      end
      actions.close(prompt_bufnr)
      local parsed = utils.parse_entry(entry)
      pickers
        .new(opts, {
          prompt_title = "Bibtex fields",
          sorter = conf.generic_sorter(opts),
          finder = finders.new_table({
            results = utils.get_bibkeys(parsed),
          }),
          previewer = previewers.new_buffer_previewer({
            define_preview = function(self, bib_entry, status)
              vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, true, { parsed[bib_entry[1]] })
              vim.wo[status.preview_win].wrap = true
            end,
          }),
          attach_mappings = function(field_bufnr)
            actions.select_default:replace(function()
              local selection = action_state.get_selected_entry()
              if not selection then
                return
              end
              actions.close(field_bufnr)
              put({ parsed[selection[1]] })
            end)
            return true
          end,
        })
        :find()
    end
  end,
}
