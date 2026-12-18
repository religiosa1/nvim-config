local M = {}

-- TODO: this module won't be needed in nvim 0.13, because nvim would handle it
-- natively after https://github.com/neovim/neovim/pull/40148

-- cache of latin <-> langmapped char lookups, rebuilt when 'langmap' changes
local cache = { source = nil, lookup = {}, reverse = {} }

--- Build latin -> langmapped lookup from 'langmap' option.
---
--- Only pair form is supported ("ЙQ,йq"), commas between pairs are optional
--- (same as in nvim itself), backslash escapes the next char.
---@param langmap string
---@return table<string, string> lookup latin -> langmapped
---@return table<string, string> reverse langmapped -> latin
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
  local lookup, reverse = {}, {}
  for i = 1, #chars - 1, 2 do
    local from, to = chars[i], chars[i + 1]
    lookup[to] = lookup[to] or from
    reverse[from] = reverse[from] or to
  end
  return lookup, reverse
end

local function refresh_cache()
  local langmap = vim.o.langmap
  if cache.source ~= langmap then
    local lookup, reverse = parse_langmap(langmap)
    cache = { source = langmap, lookup = lookup, reverse = reverse }
  end
end

---@return table<string, string>
local function get_lookup()
  refresh_cache()
  return cache.lookup
end

--- Split lhs into keys: one key notation (`<C-w>`, `<Leader>`) or one char per key.
---@param lhs string
---@return string[]
local function split_keys(lhs)
  local keys = {}
  local i = 1
  while i <= #lhs do
    local key
    if lhs:sub(i, i) == "<" then
      local close = lhs:find(">", i + 1, true)
      local candidate = close and lhs:sub(i, close)
      -- lone "<" or "<foo>" isn't a key notation and is kept as a regular char
      if candidate and vim.keycode(candidate) ~= candidate then
        key = candidate
      end
    end
    key = key or lhs:match("^[%z\1-\127\194-\244][\128-\191]*", i)
    table.insert(keys, key)
    i = i + #key
  end
  return keys
end

--- Remap a single key, including the char in modifier notation (`<C-w>` -> `<C-ц>`).
---@param key string
---@param lookup table<string, string>
---@return string
local function remap_key(key, lookup)
  if lookup[key] then
    return lookup[key]
  end
  if not key:match("^<.+>$") then
    return key
  end
  local mods, name = "", key:sub(2, -2)
  while true do
    local mod, rest = name:match("^(%a%-)(.+)$")
    if not mod then
      break
    end
    mods, name = mods .. mod, rest
  end
  local mapped = lookup[name]
  if mods == "" or not mapped then
    return key
  end
  -- nvim folds shift into the char only for ascii, so non-ascii uppercase with
  -- modifiers arrives as e.g. <M-S-Р> instead of <M-Р>
  if vim.fn.tolower(mapped) ~= mapped and not mods:upper():find("S-", 1, true) then
    mods = mods .. "S-"
  end
  return "<" .. mods .. mapped .. ">"
end

--- Shallow copy of keymap spec/opts for the langmapped duplicate.
---
--- Leader duplicates lose their desc, so they don't clutter which-key popup.
---@generic T: table
---@param spec T
---@param lhs string original (non-langmapped) lhs
---@return T
local function duplicate_spec(spec, lhs)
  local duplicate = vim.tbl_extend("force", {}, spec)
  if lhs:lower():find("^<leader>") then
    duplicate.desc = nil
  end
  return duplicate
end

--- Get mapped keybinding for a lhs mapping expression.
---
--- @usage vim.keymap.set("n", langmap.get("<Leader><C-z>"), "<cmd>FooCmd<cr>")
--- -- set a duplicate for existing binding for the langmapped version as well
---
--- @param lhs string left-hand-side expression in latin/english
--- @return string lhs-expression for the langmap version (which can be the same
--- as the originally provided lhs expression)
function M.get(lhs)
  local lookup = get_lookup()
  local keys = split_keys(lhs)
  for i, key in ipairs(keys) do
    keys[i] = remap_key(key, lookup)
  end
  return table.concat(keys)
end

--- Get latin char for a langmapped one (`ц` -> `w`), nil if it isn't in 'langmap'.
---@param char string
---@return string?
function M.to_latin(char)
  refresh_cache()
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

--- Set a keybinding, duplicating LHS for langmapped version as well.
---
--- Duplicates call signature of `vim.keymap.set()` to be used as drop-in
--- replacement, where you need to set a kybinding for both english latin and
--- langmapped version
---
---@param modes string|string[] mode or modes to set the command in
---@param lhs string left-hand-side expression in english, will be remapped to langmap as well
---@param rhs string | function right-hand-side expression or a func
---@param opts vim.keymap.set.Opts? extra options
function M.set_keymap(modes, lhs, rhs, opts)
  vim.keymap.set(modes, lhs, rhs, opts)

  -- nvim already handles langmap correctly, no need to do anything here
  if vim.fn.has("nvim-0.13") then
    return
  end
  local remapped_lhs = M.get(lhs)
  if remapped_lhs ~= lhs then
    vim.keymap.set(modes, remapped_lhs, rhs, opts and duplicate_spec(opts, lhs))
  end
end

--- Add langmapped duplicates to a lazy.nvim `keys` list.
---
--- Each duplicate goes right after its original. Entries already present in
--- the list with the langmapped lhs take precedence over generated ones.
---
--- @usage keys = langmap.extend_lazy_keys { { "<leader>O", "<cmd>Oil<cr>", desc = "Oil" } }
---
---@param keys (string|LazyKeysSpec)[]
---@return (string|LazyKeysSpec)[]
function M.extend_lazy_keys(keys)
  local existing = {}
  for _, key in ipairs(keys) do
    existing[type(key) == "string" and key or key[1]] = true
  end

  local result = {}
  for _, key in ipairs(keys) do
    table.insert(result, key)
    local lhs = type(key) == "string" and key or key[1]
    local remapped_lhs = M.get(lhs)
    if remapped_lhs ~= lhs and not existing[remapped_lhs] then
      if type(key) == "string" then
        table.insert(result, remapped_lhs)
      else
        local duplicate = duplicate_spec(key, lhs)
        duplicate[1] = remapped_lhs
        table.insert(result, duplicate)
      end
    end
  end
  return result
end

--- Add langmapped duplicates to a `{ [lhs] = spec }` keymaps table (oil.nvim and such).
---
--- Entries already present in the table with the langmapped lhs take
--- precedence over generated ones.
---
--- @usage keymaps = langmap.extend_keymaps { H = { "actions.parent", mode = "n" } }
---
---@generic T
---@param keymaps table<string, T>
---@return table<string, T>
function M.extend_keymaps(keymaps)
  local result = vim.tbl_extend("force", {}, keymaps)
  for lhs, spec in pairs(keymaps) do
    local remapped_lhs = M.get(lhs)
    if remapped_lhs ~= lhs and keymaps[remapped_lhs] == nil then
      result[remapped_lhs] = type(spec) == "table" and duplicate_spec(spec, lhs) or spec
    end
  end
  return result
end

return M
