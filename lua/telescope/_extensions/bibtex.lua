local has_telescope, telescope = pcall(require, "telescope")
local bibtex_actions = require("telescope-bibtex.actions")
local utils = require("telescope-bibtex.utils")

if not has_telescope then
  error("This plugin requires telescope.nvim (https://github.com/nvim-telescope/telescope.nvim)")
end

local finders = require("telescope.finders")
local pickers = require("telescope.pickers")
local actions = require("telescope.actions")
local previewers = require("telescope.previewers")
local conf = require("telescope.config").values
local putils = require("telescope.previewers.utils")
local uv = vim.uv

local depth = 1
local wrap = false
local formats = {}
formats["tex"] = "\\cite{%s}"
formats["md"] = "@%s"
formats["markdown"] = "@%s"
formats["typst"] = "@%s"
formats["rmd"] = "@%s"
formats["quarto"] = "@%s"
formats["pandoc"] = "@%s"
formats["plain"] = "%s"
local fallback_format = "plain"
local use_auto_format = false
local user_format = ""
local user_files = {}
local files_initialized = false
local files = {}
local context_files = {}
local search_keys = { "author", "year", "title" }
local citation_format = "{{author}} ({{year}}), {{title}}."
local citation_trim_firstname = true
local citation_max_auth = 2
local user_context = false
local user_context_fallback = true
local keymaps = {}

local function default_keymaps()
  return {
    i = {
      ["<C-e>"] = bibtex_actions.entry_append,
      ["<C-c>"] = bibtex_actions.citation_append(citation_format, {
        trim_firstname = citation_trim_firstname,
        max_auth = citation_max_auth,
      }),
      ["<C-f>"] = bibtex_actions.field_append(),
    },
  }
end

--- Return `value`, or `default` if `value` is nil (unlike `or`, keeps `false`)
local function if_nil(value, default)
  if value == nil then
    return default
  end
  return value
end

local function getContextBibFiles()
  local found_files = {}
  context_files = {}
  if utils.isPandocFile() then
    found_files = utils.parsePandoc()
  elseif utils.isLatexFile() then
    found_files = utils.parseLatex()
  end
  for _, file in pairs(found_files) do
    if not utils.file_present(context_files, file) then
      table.insert(context_files, { name = file, mtime = 0, entries = {} })
    end
  end
end

local function is_hidden(name)
  return vim.fs.basename(name):sub(1, 1) == "."
end

local function getBibFiles(dir)
  for name, type in
    vim.fs.dir(dir, {
      depth = depth,
      skip = function(subdir)
        return not is_hidden(subdir)
      end,
    })
  do
    if type ~= "directory" and name:match("%.bib$") and not is_hidden(name) then
      local p = vim.fs.normalize(vim.fs.abspath(vim.fs.joinpath(dir, name)))
      if not utils.file_present(files, p) then
        table.insert(files, { name = p, mtime = 0, entries = {} })
      end
    end
  end
end

local function initFiles()
  for _, file in pairs(user_files) do
    local stat = uv.fs_stat(file)
    if stat and stat.type == "directory" then
      getBibFiles(file)
    elseif stat and stat.type == "file" then
      if not utils.file_present(files, file) then
        table.insert(files, { name = file, mtime = 0, entries = {} })
      end
    end
  end
  getBibFiles(".")
end

--- The value of the first field in `entry` matching `pattern` (which ends in a position capture
--- after the `=`), without braces, quotes and repeated whitespace.
local function field_value(entry, pattern)
  local pos = entry:match(pattern)
  if not pos then
    return nil
  end
  -- braced, quoted or bare (number or macro) value
  local value = entry:match("^%b{}", pos) or entry:match('^%b""', pos) or entry:match("^[^%s,}]+", pos)
  return value and vim.trim((value:gsub('["{}\n]', ""):gsub("%s%s+", " ")))
end

local function formatDisplay(entry)
  local display_string = ""
  local search_string = ""
  for _, val in ipairs(search_keys) do
    if tonumber(entry[val]) ~= nil then
      display_string = display_string .. " " .. "(" .. entry[val] .. ")"
      search_string = search_string .. " " .. entry[val]
    elseif entry[val] ~= nil then
      display_string = display_string .. ", " .. entry[val]
      search_string = search_string .. " " .. entry[val]
    end
  end
  return vim.trim(display_string:sub(2)), search_string:sub(2)
end

--- Parse the bib file `path` into a list of entries: the label (`name`), the lines of the entry
--- (`content`), the values of the search keys (`search_keys`) and what the picker shows and
--- matches (`display`, `ordinal`).
local function read_file(path)
  local entries = {}
  local fd = io.open(path, "r")
  if not fd then
    return entries
  end
  local data = fd:read("*a"):gsub("\r", "")
  fd:close()

  local patterns = {}
  for i, key in ipairs(search_keys) do
    patterns[i] = "%f[%w_%-]" .. utils.construct_case_insensitive_pattern(key) .. "%s*=%s*()"
  end
  local show_label = vim.list_contains(search_keys, "label")

  local init = 1
  while true do
    local first, last = data:find("@%w*%s*%b{}", init)
    if not first then
      break
    end
    init = last + 1
    local entry = data:sub(first, last)
    local label = entry:match("^@%w*%s*{%s*([^{},~#%\\]+),\n")
    if label then
      label = vim.trim(label)
      local fields = { label = show_label and label or nil }
      for i, key in ipairs(search_keys) do
        fields[key] = field_value(entry, patterns[i]) or fields[key]
      end
      local display, ordinal = formatDisplay(fields)
      entries[#entries + 1] = {
        name = label,
        content = vim.split(entry, "\n"),
        search_keys = fields,
        display = display ~= "" and display or label,
        ordinal = ordinal ~= "" and ordinal or label,
      }
    end
  end
  return entries
end

local function setup_picker(context, context_fallback)
  if context then
    getContextBibFiles()
  end
  if not files_initialized then
    initFiles()
    files_initialized = true
  end
  local results = {}
  local current_files = files
  if context and (not context_fallback or next(context_files)) then
    current_files = context_files
  end
  for _, file in pairs(current_files) do
    local stat = uv.fs_stat(file.name)
    local mtime = stat and stat.mtime.sec or 0
    if mtime ~= file.mtime then
      file.entries = read_file(file.name)
      file.mtime = mtime
    end
    vim.list_extend(results, file.entries)
  end
  return results
end

local function parse_format_string(opts)
  local format_string = nil
  if opts.format_string ~= nil then
    format_string = opts.format_string
  elseif opts.format ~= nil then
    format_string = formats[opts.format]
  elseif use_auto_format then
    format_string = formats[vim.bo.filetype]
    if format_string == nil and vim.bo.filetype:match("markdown%.%a+") then
      format_string = formats["markdown"]
    end
  end
  format_string = format_string or formats[user_format]
  return format_string
end

local function parse_context(opts)
  local context = nil
  if opts.context ~= nil then
    context = opts.context
  else
    context = user_context
  end
  return context
end

local function parse_context_fallback(opts)
  local context_fallback = nil
  if opts.context_fallback ~= nil then
    context_fallback = opts.context_fallback
  else
    context_fallback = user_context_fallback
  end
  return context_fallback
end

local function bibtex_picker(opts)
  opts = opts or {}
  local format_string = parse_format_string(opts)
  local context = parse_context(opts)
  local context_fallback = parse_context_fallback(opts)
  local results = setup_picker(context, context_fallback)
  pickers
    .new(opts, {
      prompt_title = "Bibtex References",
      finder = finders.new_table({
        results = results,
        entry_maker = function(entry)
          return { value = entry.ordinal, ordinal = entry.ordinal, display = entry.display, id = entry }
        end,
      }),
      previewer = previewers.new_buffer_previewer({
        define_preview = function(self, entry, status)
          vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, true, entry.id.content)
          putils.highlighter(self.state.bufnr, "bib")
          vim.wo[status.preview_win].wrap = utils.parse_wrap(opts, wrap)
        end,
      }),
      sorter = conf.generic_sorter(opts),
      attach_mappings = function(_, map)
        if next(keymaps) == nil then
          keymaps = default_keymaps()
        end
        actions.select_default:replace(bibtex_actions.key_append(format_string))
        for mode, mappings in pairs(keymaps) do
          for key, action in pairs(mappings) do
            map(mode, key, action)
          end
        end
        return true
      end,
    })
    :find()
end

return telescope.register_extension({
  setup = function(ext_config)
    depth = ext_config.depth or depth
    local custom_formats = ext_config.custom_formats or {}
    for _, format in pairs(custom_formats) do
      formats[format.id] = format.cite_marker
    end
    if ext_config.format ~= nil and formats[ext_config.format] ~= nil then
      user_format = ext_config.format
      use_auto_format = false
    else
      user_format = fallback_format
      use_auto_format = true
    end
    user_context = if_nil(ext_config.context, user_context)
    user_context_fallback = if_nil(ext_config.context_fallback, user_context_fallback)
    if ext_config.global_files ~= nil then
      for _, file in pairs(ext_config.global_files) do
        table.insert(user_files, vim.fn.expand(file))
      end
    end
    search_keys = ext_config.search_keys or search_keys
    citation_format = ext_config.citation_format or citation_format
    citation_trim_firstname = if_nil(ext_config.citation_trim_firstname, citation_trim_firstname)
    citation_max_auth = ext_config.citation_max_auth or citation_max_auth
    wrap = if_nil(ext_config.wrap, wrap)
    keymaps = vim.tbl_deep_extend("force", default_keymaps(), ext_config.mappings or {}) --[[@as table]]
  end,
  exports = {
    bibtex = bibtex_picker,
  },
})
