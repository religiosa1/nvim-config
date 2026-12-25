--- blink.cmp source completing tags in the frontmatter `tags:` field.
--- markdown_oxide only completes tags after `#`, which starts a comment in yaml.
local M = {}

--- Partial tag before the cursor, or nil when the cursor isn't in a `tags:` value.
--- Handles `tags: a, b`, `tags: [a, b]` and `- a` block lists.
---@param lines string[] buffer lines, at least up to the cursor row
---@param row integer 1-based cursor row
---@param col integer 0-based cursor byte column
---@return string?
function M.partial_tag(lines, row, col)
  if row < 2 or lines[1] ~= "---" then
    return nil
  end
  for i = 2, row - 1 do
    if lines[i] == "---" then
      return nil
    end
  end

  local before = lines[row]:sub(1, col)
  local value = before:match("^tags:%s+(.*)$")
  if not value then
    value = before:match("^%s*%-%s+(.*)$")
    local key_row = row - 1
    while value and lines[key_row]:match("^%s*%-%s") do
      key_row = key_row - 1
    end
    if not value or not lines[key_row]:match("^tags:%s*$") then
      return nil
    end
  end
  -- past the closing bracket, or in a yaml comment
  if value:find("[%]#]") then
    return nil
  end
  return value:match("[^%s,%[\"']*$")
end

---@return vim.lsp.Client?
local function get_client()
  return vim.lsp.get_clients({ bufnr = 0, name = "markdown_oxide" })[1]
end

---@return string? partial tag before the cursor of the current window
local function partial_tag_at_cursor()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  return M.partial_tag(vim.api.nvim_buf_get_lines(0, 0, row, false), row, col)
end

--- Whether tag completion applies at the cursor
---@return boolean
function M.is_active()
  return vim.bo.filetype == "markdown" and partial_tag_at_cursor() ~= nil and get_client() ~= nil
end

--- Unique tag names (without `#`) from markdown_oxide workspace symbols.
--- Tags on the cursor line are skipped: oxide indexes the half-typed one too.
---@param symbols lsp.SymbolInformation[]
---@param path string path of the current buffer
---@param row integer 1-based cursor row
---@return string[]
function M.collect_tags(symbols, path, row)
  local seen, tags = {}, {}
  for _, symbol in ipairs(symbols) do
    local tag = symbol.kind == vim.lsp.protocol.SymbolKind.Constant and symbol.name:match("^#(.+)$")
    if tag and not seen[tag] then
      local location = symbol.location
      local on_cursor_line = location.range.start.line == row - 1 and vim.uri_to_fname(location.uri) == path
      if not on_cursor_line then
        seen[tag] = true
        tags[#tags + 1] = tag
      end
    end
  end
  return tags
end

function M.new()
  return setmetatable({}, { __index = M })
end

function M:enabled()
  return M.is_active()
end

function M:get_completions(context, callback)
  local client = get_client()
  local partial = partial_tag_at_cursor()
  if not client or not partial then
    callback()
    return
  end

  local row, col = unpack(context.cursor)
  local path = vim.api.nvim_buf_get_name(context.bufnr)
  local _, request_id = client:request("workspace/symbol", { query = "#" }, function(_, symbols)
    local items = vim.tbl_map(function(tag)
      return {
        label = tag,
        kind = vim.lsp.protocol.CompletionItemKind.Constant,
        textEdit = {
          newText = tag,
          range = {
            start = { line = row - 1, character = col - #partial },
            ["end"] = { line = row - 1, character = col },
          },
        },
      }
    end, M.collect_tags(symbols or {}, path, row))
    callback { items = items, is_incomplete_forward = false, is_incomplete_backward = false }
  end, context.bufnr)

  return function()
    if request_id then
      client:cancel_request(request_id)
    end
  end
end

return M
