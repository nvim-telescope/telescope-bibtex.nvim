local t = require("test.testutil")
local sut = require("tests.sut")
local describe, it, eq = t.describe, t.it, t.eq
local n = require("test.functional.testnvim")()
local exec_lua = n.exec_lua

-- telescope-bibtex keeps the found files and its config in module state
sut.setup_each()

--- Edit `file` (see picker_helpers.edit), set up the extension with `config`, open the picker with
--- `opts` and return the citation keys it shows.
local function keys(file, config, opts, count)
  return exec_lua(function()
    local h = require("tests.picker_helpers")
    h.edit(file)
    h.setup(config)
    return h.keys(h.picker(opts, count))
  end)
end

--- Edit `file`, set up the extension with `config`, open the picker with `opts`, narrow it to the
--- entry matching `query`, press `key` and return the lines of the buffer.
local function insert(file, config, opts, query, key)
  return exec_lua(function()
    local h = require("tests.picker_helpers")
    h.edit(file)
    h.setup(config)
    local picker = h.picker(opts, 2)
    h.type(picker, query, 1)
    h.press(key)
    return h.lines()
  end)
end

describe("bib files", function()
  it("are found in the cwd, without hidden or nested files", function()
    eq({ "doe2000", "knuth84" }, keys(nil, {}, {}, 2))
  end)

  it("are found in subdirectories up to `depth`", function()
    eq({ "doe2000", "knuth84", "other" }, keys(nil, { depth = 2 }, {}, 3))
  end)

  it("include `global_files`", function()
    exec_lua(function()
      local h = require("tests.picker_helpers")
      local eq = require("test.assert").eq
      local fixtures = vim.fs.abspath("tests/fixtures")
      vim.cmd.cd(vim.fn.tempname():match(".*[/\\]")) -- a directory without bib files
      h.setup({ global_files = { fixtures .. "/refs.bib", fixtures .. "/sub" } })
      eq({ "doe2000", "knuth84", "other" }, h.keys(h.picker({}, 3)))
    end)
  end)

  it("are reread when they change", function()
    exec_lua(function()
      local h = require("tests.picker_helpers")
      local eq = require("test.assert").eq
      local dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")
      vim.cmd.cd(dir)
      vim.fn.writefile({ "@misc{one,", "  title = {One},", "}" }, "a.bib")
      h.setup()
      eq({ "one" }, h.keys(h.picker({}, 1)))
      require("telescope.actions").close(vim.api.nvim_get_current_buf())
      vim.fn.writefile({ "@misc{one,", "  title = {One},", "}", "@misc{two,", "  title = {Two},", "}" }, "a.bib")
      eq({ "one", "two" }, h.keys(h.picker({}, 2)))
    end)
  end)

  it("are parsed again only when they change, also for the context", function()
    eq(
      { 1, 1, 2, 2 },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        h.edit("doc.tex")
        h.setup()
        local reads = 0
        local io_open = io.open
        ---@diagnostic disable-next-line: duplicate-set-field
        io.open = function(path, ...)
          reads = reads + (path:match("%.bib$") and 1 or 0)
          return io_open(path, ...)
        end
        local counts = {}
        for _, opts in ipairs({ { context = true }, { context = true }, {}, {} }) do
          local picker = h.picker(opts, opts.context and 1 or 2)
          require("telescope.actions").close(picker.prompt_bufnr)
          counts[#counts + 1] = reads
        end
        io.open = io_open
        return counts
      end)
    )
  end)

  it("follow the cwd", function()
    exec_lua(function()
      local h = require("tests.picker_helpers")
      local eq = require("test.assert").eq
      h.edit()
      h.setup()
      require("telescope.actions").close(h.picker({}, 2).prompt_bufnr)
      vim.cmd.cd("sub")
      eq({ "other" }, h.keys(h.picker({}, 1)))
    end)
  end)

  it("are parsed completely, each entry once", function()
    exec_lua(function()
      local h = require("tests.picker_helpers")
      local eq = require("test.assert").eq
      local dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")
      vim.cmd.cd(dir)
      -- a header longer than the entries, blank lines between entries and a duplicate label
      local lines = { "% " .. ("x"):rep(200), "" }
      for i = 1, 500 do
        vim.list_extend(lines, { ("@misc{key%d,"):format(i), ("  title = {Title %d},"):format(i), "}", "" })
      end
      vim.list_extend(lines, { "@misc{key1,", "  title = {Duplicate},", "}" })
      vim.fn.writefile(lines, "big.bib")
      h.setup()
      local picker = h.picker({}, 501)
      local titles = {}
      for entry in picker.manager:iter() do
        if entry.id.name == "key1" then
          titles[#titles + 1] = entry.id.content[2]
        end
      end
      table.sort(titles)
      eq({ "  title = {Duplicate},", "  title = {Title 1}," }, titles)
    end)
  end)
end)

describe("results", function()
  it("show the search keys", function()
    eq(
      { "Doe, John Alan and Roe, Richard and Poe, Edgar Allan (2000), Three Authors" },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        h.edit()
        h.setup()
        local picker = h.picker({}, 2)
        h.type(picker, "Three", 1)
        return { require("telescope.actions.state").get_selected_entry().display }
      end)
    )
  end)

  it("match whole field names", function()
    eq(
      { "Long Title (2001), 2020-01-01" },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        local dir = vim.fn.tempname()
        vim.fn.mkdir(dir, "p")
        vim.cmd.cd(dir)
        vim.fn.writefile({
          "@misc{k,",
          "  short-title = {Short},",
          "  title = {Long Title},",
          "  year = 2001,",
          "  date-added = {2020-01-01},",
          "}",
        }, "a.bib")
        h.setup({ search_keys = { "title", "year", "date-added" } })
        h.picker({}, 1)
        return { require("telescope.actions.state").get_selected_entry().display }
      end)
    )
  end)

  it("are previewed", function()
    eq(
      { "@article{knuth84,", true },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        h.edit()
        h.setup({ wrap = true })
        local picker = h.picker({}, 2)
        h.type(picker, "Knuth", 1)
        vim.wait(1000, function()
          return picker.preview_win ~= nil
            and vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(picker.preview_win), 0, 1, false)[1] ~= ""
        end)
        local buf = vim.api.nvim_win_get_buf(picker.preview_win)
        return { vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1], vim.wo[picker.preview_win].wrap }
      end)
    )
  end)
end)

describe("context", function()
  it("uses the files of the document", function()
    eq({ "other" }, keys("doc.tex", { context = true }, {}, 1))
    eq({ "other" }, keys("doc.md", { context = true }, {}, 1))
  end)

  it("falls back to all files", function()
    eq({ "doe2000", "knuth84" }, keys("nocontext.tex", { context = true }, {}, 2))
  end)

  it("can disable the fallback", function()
    eq({}, keys("nocontext.tex", { context = true, context_fallback = false }, {}, 0))
  end)

  it("can be set per picker", function()
    eq({ "doe2000", "knuth84" }, keys("doc.tex", { context = true }, { context = false }, 2))
    eq({ "other" }, keys("doc.tex", {}, { context = true }, 1))
  end)
end)

describe("<CR>", function()
  it("inserts the key formatted for the filetype", function()
    eq({ "\\cite{knuth84}" }, insert("tex", {}, {}, "Knuth", "<CR>"))
    eq({ "@knuth84" }, insert("markdown", {}, {}, "Knuth", "<CR>"))
    eq({ "knuth84" }, insert("text", {}, {}, "Knuth", "<CR>"))
  end)

  it("uses the configured format", function()
    eq({ "@knuth84" }, insert("tex", { format = "markdown" }, {}, "Knuth", "<CR>"))
    eq({ "\\citep{knuth84}" }, insert("text", {}, { format_string = "\\citep{%s}" }, "Knuth", "<CR>"))
    eq(
      { "[[knuth84]]" },
      insert(
        "tex",
        { format = "wiki", custom_formats = { { id = "wiki", cite_marker = "[[%s]]" } } },
        {},
        "Knuth",
        "<CR>"
      )
    )
  end)

  it("does nothing without a match", function()
    eq(
      { true, { "" } },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        h.edit("tex")
        h.setup()
        local picker = h.picker({}, 2)
        h.type(picker, "nomatch", 0)
        local ok = pcall(require("telescope-bibtex.actions").key_append("%s"), picker.prompt_bufnr)
        require("telescope.actions").close(picker.prompt_bufnr)
        return { ok, h.lines() }
      end)
    )
  end)
end)

describe("mappings", function()
  it("<C-e> inserts the entry", function()
    eq({
      "@article{knuth84,",
      "  author = {Knuth, Donald E.},",
      "  title = {Literate Programming},",
      "  journal = {The Computer Journal},",
      "  year = 1984,",
      "}",
    }, vim.list_slice(insert("text", {}, {}, "Knuth", "<C-e>"), 1, 6))
  end)

  it("<C-c> inserts the citation", function()
    eq({ "Doe, J. A., Roe, R., et al. (2000), Three Authors." }, insert("text", {}, {}, "Three", "<C-c>"))
  end)

  it("<C-c> uses the citation options", function()
    eq(
      { "Doe, John Alan, et al.: Three Authors [2020-01-01] https://example.org/a%20b" },
      insert("text", {
        citation_format = "{{author}}: {{title}} [{{date-added}}] {{url}}",
        citation_trim_firstname = false,
        citation_max_auth = 1,
      }, {}, "Three", "<C-c>")
    )
  end)

  it("<C-f> inserts a field", function()
    eq(
      { "2000" },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        local action_state = require("telescope.actions.state")
        h.edit("text")
        h.setup()
        local picker = h.picker({}, 2)
        h.type(picker, "Three", 1)
        vim.api.nvim_feedkeys(vim.keycode("<C-f>"), "xt", false)
        local fields = action_state.get_current_picker(vim.api.nvim_get_current_buf())
        assert(h.wait_for(fields, 9), "expected 9 fields")
        h.type(fields, "year", 1)
        h.press("<CR>")
        return h.lines()
      end)
    )
  end)

  it("are merged with the user's mappings", function()
    eq(
      { "<C-C>", "<C-E>", "<C-F>", "<C-X>" },
      exec_lua(function()
        local h = require("tests.picker_helpers")
        h.edit()
        h.setup({ mappings = { i = { ["<C-x>"] = function() end } } })
        h.picker({}, 2)
        local maps = {}
        for _, map in ipairs(vim.api.nvim_buf_get_keymap(0, "i")) do
          if map.lhs:upper():match("^<C%-[CEFX]>$") then
            maps[#maps + 1] = map.lhs:upper()
          end
        end
        table.sort(maps)
        return maps
      end)
    )
  end)
end)
