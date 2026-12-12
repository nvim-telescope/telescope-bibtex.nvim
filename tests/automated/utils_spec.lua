local t = require("test.testutil")
local sut = require("tests.sut")
local describe, it, eq = t.describe, t.it, t.eq
local n = require("test.functional.testnvim")()
local exec_lua = n.exec_lua

sut.setup()

--- Call `require("telescope-bibtex.utils")[name](...)` in the Nvim under test.
local function utils(name, ...)
  return exec_lua(function(...)
    return require("telescope-bibtex.utils")[name](...)
  end, ...)
end

local entry = {
  "@book{doe2000,",
  "  author = {Doe, John Alan and Roe, Richard and Poe, Edgar Allan},",
  '  title = {{Three} "Quoted" Authors},',
  '  publisher = "Some Press",',
  "  year = 2000,",
  "  month = jan,",
  "  url = {https://example.org/a%20b},",
  "  date-added = {2020-01-01},",
  "  pages = {1--10}}",
}

describe("parse_entry", function()
  it("parses braced, quoted and bare values", function()
    eq({
      type = "book",
      label = "doe2000",
      author = "Doe, John Alan and Roe, Richard and Poe, Edgar Allan",
      title = 'Three "Quoted" Authors',
      publisher = "Some Press",
      year = "2000",
      month = "jan",
      url = "https://example.org/a%20b",
      ["date-added"] = "2020-01-01",
      pages = "1–10",
    }, utils("parse_entry", entry))
  end)

  it("lowercases field names", function()
    eq("X", utils("parse_entry", { "@misc{k,", "  Title = {X}," }).title)
  end)
end)

describe("format_template", function()
  it("replaces fields and removes missing ones", function()
    eq("A (2000): ", utils("format_template", { author = "A", year = "2000" }, "{{author}} ({{year}}): {{title}}"))
  end)

  it("keeps '%' in values", function()
    eq("see a%20b", utils("format_template", { url = "a%20b" }, "see {{url}}"))
  end)

  it("handles field names with '-'", function()
    eq("on 2020", utils("format_template", { ["date-added"] = "2020" }, "on {{date-added}}"))
  end)
end)

describe("abbrev_authors", function()
  local authors = { author = "Doe, John Alan and Roe, Richard and Poe, Edgar Allan" }

  it("trims first names and shortens to two authors by default", function()
    eq("Doe, J. A., Roe, R., et al.", utils("abbrev_authors", authors))
  end)

  it("respects trim_firstname = false and max_auth", function()
    eq(
      "Doe, John Alan, Roe, Richard and Poe, Edgar Allan",
      utils("abbrev_authors", authors, { trim_firstname = false, max_auth = 3 })
    )
  end)

  it("handles 'First Last' names and a single author", function()
    eq("Knuth, D. E.", utils("abbrev_authors", { author = "Donald E. Knuth" }))
  end)
end)

describe("format_citation", function()
  it("formats an entry", function()
    eq(
      'Doe, J. A., Roe, R., et al. (2000), Three "Quoted" Authors.',
      utils("format_citation", entry, "{{author}} ({{year}}), {{title}}.")
    )
  end)
end)

describe("helpers", function()
  it("split_str", function()
    eq({ "a", "b", "" }, utils("split_str", "a,b,", ","))
  end)

  it("make_initials", function()
    eq("J. A.", utils("make_initials", "John Alan", "."))
  end)

  it("construct_case_insensitive_pattern", function()
    eq("[aA][uU]_1", utils("construct_case_insensitive_pattern", "au_1"))
    eq("[dD][aA]%-[aA]", utils("construct_case_insensitive_pattern", "da-a"))
  end)

  it("clean_accents", function()
    eq("Gauß", utils("clean_accents", "Gau\\ss"))
  end)

  it("get_bibkeys", function()
    local keys = utils("get_bibkeys", { title = "x", year = "y" })
    table.sort(keys)
    eq({ "title", "year" }, keys)
  end)

  it("parse_wrap", function()
    eq(true, utils("parse_wrap", {}, true))
    eq(false, utils("parse_wrap", { wrap = false }, true))
  end)
end)
