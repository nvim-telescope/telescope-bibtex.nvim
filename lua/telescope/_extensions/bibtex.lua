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
local search_keys = { "author", "year", "title" }
local citation_format = "{{author}} ({{year}}), {{title}}."
local citation_trim_firstname = true
local citation_max_auth = 2
local user_context = false
local user_context_fallback = true
local keymaps = {}

--- Parsed bib files by path, with the size and mtime of the file when it was parsed.
---@type table<string, { size: integer, sec: integer, nsec: integer, entries: table[] }>
local cache = {}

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

local function is_hidden(name)
  return vim.fs.basename(name):sub(1, 1) == "."
end

--- Append the .bib files in `dir` (up to `depth`, without hidden files) to `files`.
local function find_bib_files(dir, files)
  for name, type in
    vim.fs.dir(dir, {
      depth = depth,
      skip = function(subdir)
        return not is_hidden(subdir)
      end,
    })
  do
    if type ~= "directory" and name:match("%.bib$") and not is_hidden(name) then
      files[#files + 1] = vim.fs.joinpath(dir, name)
    end
  end
end

--- The bib files to search: those of the current document if `context` is set (and it has any or
--- `context_fallback` is not set), else the global files and those in the cwd.
local function bib_files(context, context_fallback)
  local files = {} ---@type string[]
  if context then
    if utils.isPandocFile() then
      files = utils.parsePandoc()
    elseif utils.isLatexFile() then
      files = utils.parseLatex()
    end
    if #files > 0 or not context_fallback then
      return files
    end
  end
  for _, file in ipairs(user_files) do
    local stat = uv.fs_stat(file)
    if stat and stat.type == "directory" then
      find_bib_files(file, files)
    elseif stat and stat.type == "file" then
      files[#files + 1] = file
    end
  end
  find_bib_files(assert(uv.cwd()), files)
  return files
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

--- The entries of the bib file `path`, parsed again only if it has changed.
local function file_entries(path)
  local stat = uv.fs_stat(path)
  if not stat then
    cache[path] = nil
    return {}
  end
  local cached = cache[path]
  if not (cached and cached.size == stat.size and cached.sec == stat.mtime.sec and cached.nsec == stat.mtime.nsec) then
    cached = { size = stat.size, sec = stat.mtime.sec, nsec = stat.mtime.nsec, entries = read_file(path) }
    cache[path] = cached
  end
  return cached.entries
end

--- The entries of all bib files to search (see `bib_files`).
local function load_entries(context, context_fallback)
  local results, seen = {}, {}
  for _, file in ipairs(bib_files(context, context_fallback)) do
    local path = vim.fs.normalize(vim.fs.abspath(file))
    if not seen[path] then
      seen[path] = true
      vim.list_extend(results, file_entries(path))
    end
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

local function bibtex_picker(opts)
  opts = opts or {}
  local format_string = parse_format_string(opts)
  local results = load_entries(if_nil(opts.context, user_context), if_nil(opts.context_fallback, user_context_fallback))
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
    user_files = {}
    for _, file in ipairs(ext_config.global_files or {}) do
      user_files[#user_files + 1] = vim.fn.expand(file)
    end
    search_keys = ext_config.search_keys or search_keys
    citation_format = ext_config.citation_format or citation_format
    citation_trim_firstname = if_nil(ext_config.citation_trim_firstname, citation_trim_firstname)
    citation_max_auth = ext_config.citation_max_auth or citation_max_auth
    wrap = if_nil(ext_config.wrap, wrap)
    keymaps = vim.tbl_deep_extend("force", default_keymaps(), ext_config.mappings or {}) --[[@as table]]
    cache = {}
  end,
  exports = {
    bibtex = bibtex_picker,
  },
})
