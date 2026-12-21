-- Emacs-style key dispatch: several handlers share one lhs; each can opt out by returning
-- false and hand the key to the next one, finally to the mapping the key had before
-- multikey took it over, or its native action.
-- Order: higher priority first; on ties buffer-local before global, then newest first.
local M = {}

local DEFAULT_PRIORITY = 5

---@class multikey.Ctx
---@field mode string
---@field lhs string
---@field buf integer

---@alias multikey.Handler fun(ctx: multikey.Ctx): boolean? false opts out

---@class multikey.Entry
---@field handler multikey.Handler
---@field priority integer
---@field buf? integer nil for global
---@field seq integer

---@type table<string, table<string, multikey.Entry[]>> mode -> lhs -> sorted entries
local registry = {}
---@type table<string, table<string, table>> mode -> lhs -> global mapping multikey replaced
local replaced = {}
local seq = 0

local function precedes(a, b)
  if a.priority ~= b.priority then
    return a.priority > b.priority
  end
  if (a.buf == nil) ~= (b.buf == nil) then
    return a.buf ~= nil
  end
  return a.seq > b.seq
end

local function fallback(mode, lhs)
  local count = (mode == "n" or mode == "x") and vim.v.count > 0 and tostring(vim.v.count) or ""
  local map = replaced[mode][lhs]
  if map and map.callback and map.expr ~= 1 then
    return map.callback()
  end
  local keys, remap = vim.keycode(lhs), false -- no remap, or we'd recurse into ourselves
  local alt_key = mode == "i" and lhs:match("^<M%-(.+)>$")
  if alt_key and not map then
    -- typed unmapped, insert mode takes <M-x> as <Esc>x; fed it would insert x
    keys = vim.keycode("<Esc>" .. (#alt_key == 1 and alt_key or "<" .. alt_key .. ">"))
  end
  if map then
    keys, remap = map.rhs and vim.keycode(map.rhs) or "", map.noremap ~= 1
    if map.expr == 1 then
      keys = map.callback and map.callback() or vim.api.nvim_eval(map.rhs)
      keys = map.replace_keycodes == 1 and vim.keycode(keys) or keys
    end
  end
  -- "i": run before any keys already typed ahead
  vim.api.nvim_feedkeys(count .. keys, remap and "im" or "in", false)
end

local function dispatch(mode, lhs)
  local buf = vim.api.nvim_get_current_buf()
  for _, entry in ipairs(registry[mode][lhs]) do
    if entry.buf == nil or entry.buf == buf then
      if entry.handler { mode = mode, lhs = lhs, buf = buf } ~= false then
        return
      end
    end
  end
  fallback(mode, lhs)
end

vim.api.nvim_create_autocmd("BufWipeout", {
  group = vim.api.nvim_create_augroup("multikey", { clear = true }),
  callback = function(ev)
    for _, by_lhs in pairs(registry) do
      for _, entries in pairs(by_lhs) do
        for i = #entries, 1, -1 do
          if entries[i].buf == ev.buf then
            table.remove(entries, i)
          end
        end
      end
    end
  end,
})

---@class multikey.Opts
---@field buffer? boolean|integer true/0 for the current buffer
---@field priority? integer higher runs first, default 5
---@field desc? string

---@param mode string|string[]
---@param lhs string
---@param handler multikey.Handler
---@param opts? multikey.Opts
function M.set(mode, lhs, handler, opts)
  opts = opts or {}
  lhs = vim.fn.keytrans(vim.keycode(lhs)) -- "<tab>" and "<Tab>" must share one entry list
  local buf = opts.buffer
  if buf == true or buf == 0 then
    buf = vim.api.nvim_get_current_buf()
  elseif buf == false then
    buf = nil
  end
  ---@cast buf integer?

  -- re-running an ftplugin (:e!) adds the same handler again; harmless since it
  -- shadows its twin, add an id-based replace if the lists ever grow noticeably.
  local modes = type(mode) == "string" and { mode } or mode
  ---@cast modes string[]
  for _, m in ipairs(modes) do
    registry[m] = registry[m] or {}
    local entries = registry[m][lhs]
    if not entries then
      entries = {}
      registry[m][lhs] = entries
      replaced[m] = replaced[m] or {}
      for _, map in ipairs(vim.api.nvim_get_keymap(m)) do
        if vim.fn.keytrans(vim.keycode(map.lhs)) == lhs then
          replaced[m][lhs] = map
        end
      end
      vim.keymap.set(m, lhs, function()
        dispatch(m, lhs)
      end, { desc = opts.desc or ("Multikey " .. lhs) })
    end
    seq = seq + 1
    table.insert(entries, { handler = handler, priority = opts.priority or DEFAULT_PRIORITY, buf = buf, seq = seq })
    table.sort(entries, precedes)
  end
end

return M
