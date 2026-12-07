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
        keymaps = { stop = { modes = { n = "<leader>ac" } } },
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
    { "<leader>aa", "<cmd>CodeCompanionChat Toggle<CR>", mode = "n", desc = "Toggle chat" },
    { "<leader>aa", ":CodeCompanionChat Add<CR>", mode = "x", desc = "Add selection to chat" },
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
