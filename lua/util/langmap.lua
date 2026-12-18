local M = {}

-- Since 0.13 nvim applies 'langmap' to mapping lhs natively, so no langmapped
-- duplicates are needed. What's left covers the gaps: chords (see the
-- workaround in config/keymaps.lua) and getcharstr() input in plugins.

-- cache of langmapped -> latin char lookups, rebuilt when 'langmap' changes
local cache = { source = nil, reverse = {} }

--- Build langmapped -> latin lookup from 'langmap' option.
---
--- Only pair form is supported ("ЙQ,йq"), commas between pairs are optional
--- (same as in nvim itself), backslash escapes the next char.
---@param langmap string
---@return table<string, string>
local function parse_langmap(langmap)
  local chars = {}
  local escaped = false
  for _, char in ipairs(vim.fn.split(langmap, "\\zs")) do
    if escaped then
      table.insert(chars, char)
      escaped = false
    elseif char == "\\" then
      escaped = true
    elseif char == ";" then
      error("langmap: 'abc;xyz' form is not supported")
    elseif char ~= "," then
      table.insert(chars, char)
    end
  end
  -- NOTE: escaped commas get here as regular chars, so plain char pairing is fine
  local reverse = {}
  for i = 1, #chars - 1, 2 do
    local from, to = chars[i], chars[i + 1]
    reverse[from] = reverse[from] or to
  end
  return reverse
end

--- Get latin char for a langmapped one (`ц` -> `w`), nil if it isn't in 'langmap'.
---@param char string
---@return string?
function M.to_latin(char)
  local langmap = vim.o.langmap
  if cache.source ~= langmap then
    cache = { source = langmap, reverse = parse_langmap(langmap) }
  end
  return cache.reverse[char]
end

--- Wrap fn so getcharstr() calls inside it return latin chars (`ц` -> `w`).
---
--- getchar-style input bypasses 'langmap', so plugins reading a follow-up char
--- (mini.ai textobject id, mini.surround id) get the raw cyrillic one.
--- Scoped to fn's call, other prompts (flash labels) still see the raw chars.
---@generic F: function
---@param fn F
---@return F
function M.with_latin_getcharstr(fn)
  return function(...)
    local getcharstr = vim.fn.getcharstr
    vim.fn.getcharstr = function(...)
      local char = getcharstr(...)
      return M.to_latin(char) or char
    end
    local result = vim.F.pack_len(pcall(fn, ...))
    vim.fn.getcharstr = getcharstr
    if not result[1] then
      error(result[2], 0)
    end
    return unpack(result, 2, result.n)
  end
end

--- Re-set existing Lua callback mappings with `with_latin_getcharstr()` applied.
---@param modes string[]
---@param lhs_list string[]
function M.wrap_getcharstr_mappings(modes, lhs_list)
  for _, mode in ipairs(modes) do
    for _, lhs in ipairs(lhs_list) do
      local mapping = lhs ~= "" and vim.fn.maparg(lhs, mode, false, true) or {}
      if mapping.callback then
        vim.keymap.set(mode, lhs, M.with_latin_getcharstr(mapping.callback), {
          expr = mapping.expr == 1,
          remap = mapping.noremap == 0,
          replace_keycodes = mapping.expr == 1 and mapping.replace_keycodes == 1 or nil,
          silent = mapping.silent == 1,
          nowait = mapping.nowait == 1,
          desc = mapping.desc,
        })
      end
    end
  end
end

return M
