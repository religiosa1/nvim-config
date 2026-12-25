-- LLM edits of the visual selection, backed by a local model via llama-swap
-- (systemd user unit llama-swap.service). The model is per machine:
-- ~/.config/llama-swap/config.yaml gives it the alias "default".
--
-- Machine overrides go in the gitignored lua/plugins/codecompanion_local.lua;
-- lazy merges its opts over these, e.g.:
--   return {
--     "olimorris/codecompanion.nvim",
--     opts = {
--       interactions = {
--         chat = { adapter = { name = "anthropic", model = "claude-sonnet-5-5" } },
--         inline = { adapter = { name = "anthropic", model = "claude-haiku-5-5" } },
--       },
--     },
--   }
--
-- For an agent on its default model use a plain string, as a table would keep
-- the "default" model from below, and raise the inline cap meant for local models:
--   chat = { adapter = "codex" },
--   inline = { adapter = "codex", opts = { max_context_tokens = 100000 } },

--- Inline preset that edits the selection right away.
---@param alias string
---@param description string
---@param instruction string
local function selection_preset(alias, description, instruction)
  return {
    interaction = "inline",
    description = description,
    opts = { alias = alias, auto_submit = true, modes = { "v" } },
    prompts = { { role = "user", content = instruction } },
  }
end

local keep_format = " Keep the formatting, markup and code identifiers unchanged."

--- Visual-mode keymap running a preset by alias; ':' adds the '<,'> range.
---@param lhs string
---@param alias string
---@param desc string
local function preset_key(lhs, alias, desc)
  return { lhs, ":CodeCompanion /" .. alias .. "<CR>", mode = "x", desc = desc }
end

--- Claude Code over ACP, using the `claude` CLI login. Needs claude-agent-acp on PATH.
---@param label string
---@param model string
local function claude_backend(label, model)
  local adapter = { name = "claude_code", model = model }
  return { label = label, chat = adapter, inline = adapter, max_context_tokens = 100000 }
end

local backends = {
  claude_backend("Claude Haiku", "haiku"),
  claude_backend("Claude Sonnet", "sonnet"),
  claude_backend("Claude Opus", "opus"),
}
local has_machine_default = false

--- List this machine's configured backend first, machine overrides included.
--- Must run before the first switch replaces those settings.
---@param interactions table
local function add_machine_default(interactions)
  if has_machine_default then
    return
  end
  has_machine_default = true
  local adapter = interactions.chat.adapter
  table.insert(backends, 1, {
    label = ("Default (%s)"):format(type(adapter) == "table" and adapter.name or adapter),
    chat = adapter,
    inline = interactions.inline.adapter,
    max_context_tokens = interactions.inline.opts.max_context_tokens,
  })
end

--- Pick the backend for new chats and inline prompts, until nvim restarts.
--- An open chat keeps its own; `ga` changes it there.
local function select_backend()
  local interactions = require("codecompanion.config").interactions
  add_machine_default(interactions)
  vim.ui.select(backends, {
    prompt = "AI backend",
    format_item = function(backend)
      local is_current = vim.deep_equal(backend.chat, interactions.chat.adapter)
        and vim.deep_equal(backend.inline, interactions.inline.adapter)
      return (is_current and "● " or "  ") .. backend.label
    end,
  }, function(backend)
    if not backend then
      return
    end
    if backend.chat.name == "claude_code" and vim.fn.executable("claude-agent-acp") == 0 then
      vim.notify("claude-agent-acp is not on PATH", vim.log.levels.ERROR, { title = "CodeCompanion" })
      return
    end
    interactions.chat.adapter = backend.chat
    interactions.inline.adapter = backend.inline
    interactions.inline.opts.max_context_tokens = backend.max_context_tokens
    vim.notify("New prompts use " .. backend.label, vim.log.levels.INFO, { title = "CodeCompanion" })
  end)
end

--- Show the last chat, or a new one, as a regular listed buffer in the current window.
local function open_chat_as_buffer()
  local codecompanion = require("codecompanion")
  local window_opts = { layout = "buffer" }

  local chat = codecompanion.last_chat()
  if chat and chat.ui:is_visible() and not vim.deep_equal(chat.ui.window_opts, window_opts) then
    -- fails when the split is the only window left, which is full-size already
    pcall(chat.ui.hide, chat.ui)
  end
  if chat and chat.ui:is_visible() then
    chat.ui.window_opts = window_opts
    vim.api.nvim_set_current_win(chat.ui.winnr)
  else
    codecompanion.toggle_chat { window_opts = window_opts }
    chat = codecompanion.last_chat()
  end
  if not chat then
    return
  end

  local bufnr = chat.bufnr
  vim.bo[bufnr].buflisted = true
  local group = vim.api.nvim_create_augroup("codecompanion_listed_chat_" .. bufnr, { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "InsertLeave" }, {
    group = group,
    buffer = bufnr,
    desc = "Relist the chat, as completing a slash command unlists it",
    callback = function()
      vim.bo[bufnr].buflisted = true
    end,
  })
  vim.api.nvim_create_autocmd("BufUnload", {
    group = group,
    buffer = bufnr,
    desc = "Stop the agent when the chat is closed from the bufferline",
    callback = vim.schedule_wrap(function()
      local closed_chat = codecompanion.buf_get_chat(bufnr)
      if closed_chat then
        closed_chat:close()
      end
      pcall(vim.api.nvim_del_augroup_by_id, group)
    end),
  })
end

--- Toggle the chat split, also for a chat last shown as a regular buffer.
local function toggle_chat_split()
  require("codecompanion").toggle_chat { window_opts = { default = true } }
end

--- Spinner notification while an inline request runs; codecompanion draws none itself.
local function setup_inline_progress()
  local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
  local notif_id = "codecompanion_inline"
  local timer ---@type uv.uv_timer_t?
  local started_at = 0

  local group = vim.api.nvim_create_augroup("codecompanion_inline_progress", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "CodeCompanionInlineStarted",
    callback = function(event)
      local adapter = vim.tbl_get(event.data or {}, "adapter") or {}
      -- ACP adapters report no model
      local model = adapter.model or adapter.formatted_name or "LLM"
      started_at = vim.uv.hrtime()
      if timer then
        timer:close()
      end
      local this_timer = assert(vim.uv.new_timer())
      timer = this_timer
      local frame = 0
      this_timer:start(
        0,
        100,
        vim.schedule_wrap(function()
          -- a tick queued before Finished must not overwrite its message
          if timer ~= this_timer then
            return
          end
          frame = frame % #spinner + 1
          local elapsed = (vim.uv.hrtime() - started_at) / 1e9
          vim.notify(("%s · %.0fs"):format(model, elapsed), vim.log.levels.INFO, {
            id = notif_id,
            title = "CodeCompanion",
            icon = spinner[frame],
            timeout = false,
          })
        end)
      )
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "CodeCompanionInlineFinished",
    callback = function()
      if not timer then
        return
      end
      timer:close()
      timer = nil
      vim.notify(("Finished in %.1fs"):format((vim.uv.hrtime() - started_at) / 1e9), vim.log.levels.INFO, {
        id = notif_id,
        title = "CodeCompanion",
        icon = "",
        timeout = 2000,
      })
    end,
  })
end

return {
  "olimorris/codecompanion.nvim",
  version = "^20",
  init = setup_inline_progress,
  dependencies = {
    "nvim-lua/plenary.nvim",
    "nvim-treesitter/nvim-treesitter",
  },
  cmd = { "CodeCompanion", "CodeCompanionChat", "CodeCompanionActions" },
  opts = {
    adapters = {
      http = {
        llama_swap = function()
          return require("codecompanion.adapters").extend("openai_compatible", {
            formatted_name = "llama-swap",
            env = {
              url = "http://127.0.0.1:12434",
              -- any literal works; keeps OPENAI_API_KEY from being sent here
              api_key = "local",
            },
            -- choices come from llama-swap's /v1/models
            schema = { model = { default = "default" } },
          })
        end,
      },
    },
    interactions = {
      chat = { adapter = { name = "llama_swap", model = "default" } },
      inline = {
        adapter = { name = "llama_swap", model = "default" },
        -- the whole buffer is shared by default; local prompt processing runs
        -- ~100-500 tok/s depending on the machine, so cap it to keep edits quick
        opts = { max_context_tokens = 3000 },
        -- buffer-local, only while a request runs
        keymaps = { stop = { modes = { n = "<leader>ax" } } },
      },
    },
    -- CLAUDE.md/AGENTS.md add latency and little value to one-line edits
    rules = { opts = { inline = { autoload = {} } } },
    display = { diff = { enabled = false } },
    prompt_library = {
      ["Translate to Russian"] = selection_preset(
        "ru",
        "Translate the selection into Russian",
        "Translate the selected text into Russian." .. keep_format
      ),
      ["Translate to English"] = selection_preset(
        "en",
        "Translate the selection into English",
        "Translate the selected text into English." .. keep_format
      ),
      ["Translate to Polish"] = selection_preset(
        "pl",
        "Translate the selection into Polish",
        "Translate the selected text into Polish." .. keep_format
      ),
      ["Rephrase"] = selection_preset(
        "rephrase",
        "Rephrase the selection",
        "Rephrase the selected text so it reads more clearly and naturally, in the same language and with the same meaning."
          .. keep_format
      ),
      ["Fix Grammar"] = selection_preset(
        "grammar",
        "Fix spelling and grammar in the selection",
        "Fix spelling, grammar and punctuation in the selected text. Change nothing else." .. keep_format
      ),
    },
  },
  keys = {
    { "<leader>a", "", desc = "+ai", mode = { "n", "x" } },
    { "<leader>ai", ":CodeCompanion<CR>", mode = { "n", "x" }, desc = "Inline prompt" },
    { "<leader>aa", toggle_chat_split, mode = "n", desc = "Toggle chat" },
    { "<leader>aA", open_chat_as_buffer, desc = "Open chat as buffer" },
    { "<leader>aa", ":CodeCompanionChat Add<CR>", mode = "x", desc = "Add selection to chat" },
    { "<leader>ac", select_backend, desc = "Choose backend" },
    { "<leader>ap", "<cmd>CodeCompanionActions<CR>", mode = { "n", "x" }, desc = "Action palette" },
    {
      "<leader>aU",
      function()
        vim.system(
          { "curl", "-sf", "-X", "POST", "http://127.0.0.1:12434/api/models/unload" },
          {},
          vim.schedule_wrap(function(result)
            local ok = result.code == 0
            vim.notify(
              ok and "Local models unloaded" or "llama-swap unreachable",
              ok and vim.log.levels.INFO or vim.log.levels.WARN
            )
          end)
        )
      end,
      desc = "Unload local models",
    },
    preset_key("<leader>ar", "ru", "Translate to Russian"),
    preset_key("<leader>ae", "en", "Translate to English"),
    preset_key("<leader>al", "pl", "Translate to Polish"),
    preset_key("<leader>aw", "rephrase", "Rephrase"),
    preset_key("<leader>ag", "grammar", "Fix grammar"),
  },
}
