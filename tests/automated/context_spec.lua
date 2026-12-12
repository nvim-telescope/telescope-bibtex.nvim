local t = require("test.testutil")
local sut = require("tests.sut")
local describe, it, eq = t.describe, t.it, t.eq
local n = require("test.functional.testnvim")()
local exec_lua = n.exec_lua

sut.setup()

--- Edit `lines` in a buffer named `name` in the fixtures directory and return what
--- `utils.parseLatex()` or `utils.parsePandoc()` finds, relative to that directory.
local function context(name, lines)
  return exec_lua(function()
    local utils = require("telescope-bibtex.utils")
    local dir = vim.fs.abspath("tests/fixtures")
    vim.cmd.enew({ bang = true })
    vim.api.nvim_buf_set_name(0, dir .. "/" .. name)
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.cmd.filetype("detect")
    local found = utils.isLatexFile() and utils.parseLatex() or utils.isPandocFile() and utils.parsePandoc() or {}
    vim.cmd.bwipeout({ bang = true })
    return vim.tbl_map(function(f)
      -- relative paths would be resolved against the cwd (the repo), not the buffer
      return vim.fs.relpath(dir, vim.fs.abspath(f)) or ("outside fixtures: " .. f)
    end, found)
  end)
end

describe("LaTeX context", function()
  it("finds \\addbibresource", function()
    eq({ "sub/other.bib" }, context("ctx1.tex", { "\\documentclass{article}", "\\addbibresource{sub/other.bib}" }))
  end)

  it("finds \\bibliography with several files and adds .bib", function()
    eq(
      { "refs.bib", "sub/other.bib" },
      context("ctx2.tex", { "\\documentclass{article}", "\\bibliography{refs,sub/other}" })
    )
  end)

  it("ignores commented and missing files", function()
    eq({}, context("ctx3.tex", { "\\documentclass{article}", "% \\addbibresource{refs.bib}", "\\bibliography{nope}" }))
  end)
end)

describe("pandoc context", function()
  it("finds a single bibliography", function()
    eq({ "sub/other.bib" }, context("ctx1.md", { "---", "bibliography: sub/other.bib", "---" }))
  end)

  it("finds a list of bibliographies", function()
    eq(
      { "refs.bib", "sub/other.bib" },
      context("ctx2.md", { "---", "bibliography:", "- refs.bib", "- sub/other.bib", "---" })
    )
  end)

  it("finds an inline list of bibliographies", function()
    eq({ "refs.bib", "sub/other.bib" }, context("ctx3.md", { "---", "bibliography: [refs.bib, sub/other.bib]", "---" }))
  end)
end)
