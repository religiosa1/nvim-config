-- Show the current Claude Code conversation next to its <C-g> prompt buffer.
local M = {}

--- Whether the buffer is a Claude Code <C-g> prompt file ($TMPDIR/claude-prompt-*.md).
---@param buf integer
function M.is_prompt_buffer(buf)
  return vim.fs.basename(vim.api.nvim_buf_get_name(buf)):match("^claude%-prompt.*%.md$") ~= nil
end

--- Id of the session that spawned this nvim: the nearest parent process with a Claude session file.
--- NOTE: the <C-g> editor doesn't get CLAUDE_CODE_SESSION_ID, only the commands Claude runs do.
---@return string?
local function parent_session_id()
  local pid = vim.uv.os_getppid()
  while pid and pid > 1 do
    local session_file = vim.fs.normalize("~/.claude/sessions/" .. pid .. ".json")
    if vim.uv.fs_stat(session_file) then
      return vim.json.decode(table.concat(vim.fn.readfile(session_file), "\n")).sessionId
    end
    local process = vim.api.nvim_get_proc(pid)
    pid = process and process.ppid
  end
end

--- Transcript of the session that spawned this nvim.
---@return string?
local function transcript_path()
  local session_id = parent_session_id()
  if session_id then
    return vim.fn.glob(vim.fs.normalize("~/.claude/projects") .. "/*/" .. session_id .. ".jsonl", false, true)[1]
  end
end

---@param content string|table
---@return string
local function text_of(content)
  if type(content) == "string" then
    return content
  end
  local parts = {}
  for _, block in ipairs(content) do
    if block.type == "text" then
      table.insert(parts, block.text)
    end
  end
  return table.concat(parts, "\n")
end

--- Conversation messages as { role, text }, tool calls and subagents skipped.
---@param path string
---@return { role: string, text: string }[]
function M.read_messages(path)
  local messages = {}
  for line in io.lines(path) do
    local ok, entry = pcall(vim.json.decode, line, { luanil = { object = true, array = true } })
    if ok and (entry.type == "user" or entry.type == "assistant") and not entry.isSidechain and entry.message then
      local text = text_of(entry.message.content or "")
      if text ~= "" then
        local last = messages[#messages]
        -- one assistant turn is spread over several records (text, tool_use, text...)
        if last and last.role == entry.message.role then
          last.text = last.text .. "\n\n" .. text
        else
          table.insert(messages, { role = entry.message.role, text = text })
        end
      end
    end
  end
  return messages
end

---@type integer?
local transcript_win

local function close_transcript()
  if transcript_win and vim.api.nvim_win_is_valid(transcript_win) then
    vim.api.nvim_win_close(transcript_win, true)
  end
  transcript_win = nil
end

--- Show the lines in a read-only split above the prompt, and continue typing in the prompt.
---@param lines string[]
local function show(lines)
  close_transcript()
  local prompt_win = vim.api.nvim_get_current_win()
  vim.cmd("aboveleft new")
  transcript_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = "markdown"
  vim.cmd("normal! G")
  vim.api.nvim_set_current_win(prompt_win)
end

--- Open the conversation in a split.
---@param last_only boolean only the last assistant message
function M.open(last_only)
  local path = transcript_path()
  if not path then
    vim.notify("Claude transcript not found", vim.log.levels.WARN)
    return
  end
  local messages = M.read_messages(path)
  if last_only then
    for i = #messages, 1, -1 do
      if messages[i].role == "assistant" then
        return show(vim.split(messages[i].text, "\n"))
      end
    end
    return show {}
  end
  local lines = {}
  for _, message in ipairs(messages) do
    vim.list_extend(lines, { "## " .. message.role, "" })
    vim.list_extend(lines, vim.split(message.text, "\n"))
    table.insert(lines, "")
  end
  show(lines)
end

--- Buffer-local keymaps and autocmds for a prompt buffer.
---@param buf integer
function M.attach(buf)
  require("which-key").add {
    { "<leader>i", group = "Claude session transcript", buffer = buf },
  }
  vim.keymap.set("n", "<leader>ii", function()
    M.open(true)
  end, { buffer = buf, desc = "Claude: last message" })
  vim.keymap.set("n", "<leader>iI", function()
    M.open(false)
  end, { buffer = buf, desc = "Claude: full conversation" })
  vim.api.nvim_create_autocmd("QuitPre", {
    desc = "Close the transcript with the prompt, so a single :wq or ZZ exits nvim",
    group = vim.api.nvim_create_augroup("claude_transcript_" .. buf, { clear = true }),
    buffer = buf,
    callback = close_transcript,
  })
end

return M
