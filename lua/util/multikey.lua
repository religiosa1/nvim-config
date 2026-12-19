-- Emacs-style key dispatch: several handlers share one lhs; each can opt out with
-- ctx.pass() and hand the key to the next one, finally to the key's native action.
-- Order: higher priority first; on ties buffer-local before global, then newest first.
local M = {}

local DEFAULT_PRIORITY = 5

---@class multikey.Ctx
---@field mode string
---@field lhs string
---@field buf integer
---@field pass fun() opt out, let the next handler (or the native key) run

---@class multikey.Entry
---@field handler fun(ctx: multikey.Ctx)
---@field priority integer
---@field buf? integer nil for global
---@field seq integer

---@type table<string, table<string, multikey.Entry[]>> mode -> lhs -> sorted entries
local registry = {}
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
  -- "i": run before any keys already typed ahead; "n": no remap, or we'd recurse into ourselves
  vim.api.nvim_feedkeys(count .. vim.keycode(lhs), "in", false)
end

local function dispatch(mode, lhs)
  local buf = vim.api.nvim_get_current_buf()
  for _, entry in ipairs(registry[mode][lhs]) do
    if entry.buf == nil or entry.buf == buf then
      local passed = false
      entry.handler {
        mode = mode,
        lhs = lhs,
        buf = buf,
        pass = function()
          passed = true
        end,
      }
      if not passed then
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
---@param handler fun(ctx: multikey.Ctx)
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
  for _, m in ipairs(type(mode) == "table" and mode or { mode }) do
    registry[m] = registry[m] or {}
    local entries = registry[m][lhs]
    if not entries then
      entries = {}
      registry[m][lhs] = entries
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
