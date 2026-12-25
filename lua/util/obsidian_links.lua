--- Wiki link completion helpers and a blink.cmp source for `[[!note` links.
--- markdown_oxide completes other wiki links itself, but its fuzzy matcher takes
--- a leading `!` for a negation and returns the notes that don't match.
local M = {}

--- Link target typed so far in an unclosed `[[`, or nil outside of one.
---@param before string line text before the cursor
---@return string?
function M.partial_link(before)
  local target = before:match("%[%[([^%[%]|]*)$")
  -- `[[ ` is a shell test, not a link
  if target and not target:find("^%s") then
    return target
  end
end

---@return vim.lsp.Client?
local function get_client()
  return vim.lsp.get_clients({ bufnr = 0, name = "markdown_oxide" })[1]
end

---@return string?
local function partial_link_at_cursor()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  return M.partial_link(vim.api.nvim_get_current_line():sub(1, col))
end

--- Whether the cursor is in a wiki link that can be completed
---@return boolean
function M.is_active()
  return vim.bo.filetype == "markdown" and partial_link_at_cursor() ~= nil and get_client() ~= nil
end

--- Whether the link target starts with `!`, so this source has to replace oxide
---@return boolean
function M.is_bang_link()
  return M.is_active() and vim.startswith(partial_link_at_cursor() or "", "!")
end

--- Unique names of the notes starting with `!`
---@param symbols lsp.SymbolInformation[]
---@return string[]
function M.collect_bang_notes(symbols)
  local seen, names = {}, {}
  for _, symbol in ipairs(symbols) do
    if symbol.kind == vim.lsp.protocol.SymbolKind.File then
      local name = vim.fs.basename(vim.uri_to_fname(symbol.location.uri)):gsub("%.md$", "")
      if vim.startswith(name, "!") and not seen[name] then
        seen[name] = true
        names[#names + 1] = name
      end
    end
  end
  return names
end

function M.new()
  return setmetatable({}, { __index = M })
end

function M:enabled()
  return M.is_bang_link()
end

function M:get_trigger_characters()
  return { "!" }
end

function M:get_completions(context, callback)
  local client = get_client()
  local partial = partial_link_at_cursor()
  if not client or not partial then
    callback()
    return
  end

  local row, col = unpack(context.cursor)
  -- autopairs usually have closed the link already
  local closing_length = context.line:sub(col + 1, col + 2) == "]]" and 2 or 0
  local _, request_id = client:request("workspace/symbol", { query = "" }, function(_, symbols)
    local items = vim.tbl_map(function(name)
      return {
        label = name,
        kind = vim.lsp.protocol.CompletionItemKind.File,
        textEdit = {
          newText = name .. "]]",
          range = {
            start = { line = row - 1, character = col - #partial },
            ["end"] = { line = row - 1, character = col + closing_length },
          },
        },
      }
    end, M.collect_bang_notes(symbols or {}))
    callback { items = items, is_incomplete_forward = false, is_incomplete_backward = false }
  end, context.bufnr)

  return function()
    if request_id then
      client:cancel_request(request_id)
    end
  end
end

return M
