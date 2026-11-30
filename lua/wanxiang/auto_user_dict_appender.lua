---Automatically add new phrases to user dictionaries.
---
---Dependencies:
---  filters:
---    - lua_filter@*wanxiang.candidate_code_recorder*F
---
---@author amzxyz
---@author Fidel Yin <fidel.yin@hotmail.com>

---@class AutoUserDictAppenderConfig
---@field split_code_pattern string

---@class AutoUserDictAppenderState
---@field memory Memory?
---@field pending_entry DictEntry? Phrase created on the latest commit, waiting to be written.
---
---@field commit_notifier Connection?
---@field update_notifier Connection?

---@diagnostic disable-next-line: duplicate-type
---@class Env
---@field auto_user_dict_appender_config AutoUserDictAppenderConfig?
---@field auto_user_dict_appender_state AutoUserDictAppenderState?

local utils = require("utils.utils")
local candidate_code_recorder = require("wanxiang.candidate_code_recorder")

---@param text string
---@return boolean
local function is_chinese_phrase(text)
    if text == "" then
        return false
    end

    for _, cp in utf8.codes(text) do
        -- Reject ASCII (covers letters, digits, punctuation)
        if cp <= 127 then
            return false
        end
        if not utils.is_chinese_codepoint(cp) then
            return false
        end
    end

    return true
end

---Create a phrase entry from the committed composition, if it is a new phrase.
---@param ctx Context
---@param config AutoUserDictAppenderConfig
---@return DictEntry?
local function make_phrase_entry(ctx, config)
    local commit_text = ctx:get_commit_text()

    local segments = ctx.composition:toSegmentation():get_segments()
    local segments_count = #segments

    if segments_count <= 1 or utf8.len(commit_text) <= 1 or not is_chinese_phrase(commit_text) then
        return nil
    end

    ---@type string[]
    local codes = {}
    local codes_len = 0

    -- Walk all segments and collect their codes.
    for _, seg in ipairs(segments) do
        local cand = seg and seg:get_selected_candidate()
        local code = cand and candidate_code_recorder.get(cand.text)
        if not code then
            return nil
        end

        for part in code:gmatch(config.split_code_pattern) do
            codes_len = codes_len + 1
            codes[codes_len] = part
        end
    end
    if codes_len == 0 then
        return nil
    end

    -- Number of code pieces must equal the number of characters in commit_text.
    local total_chars = utf8.len(commit_text)
    if codes_len ~= total_chars then
        return nil
    end

    return utils.make_dict_entry(commit_text, table.concat(codes, " "))
end

---@param ctx Context
---@param env Env
local function commit_handler(ctx, env)
    local config = env.auto_user_dict_appender_config
    assert(config)
    local state = env.auto_user_dict_appender_state
    assert(state)

    state.pending_entry = make_phrase_entry(ctx, config)
end

---Write the phrase created on commit.
---
---On commit, each memory of the shared user dictionary commits the pending transaction and opens a new one,
---and Backspace right after the commit reverts only the last one. The update following the commit comes after
---all memories have opened their transactions, so writing here lets Backspace revert the created phrase.
---@param env Env
local function update_handler(env)
    local state = env.auto_user_dict_appender_state
    assert(state)

    local entry = state.pending_entry
    if not entry then
        return
    end
    state.pending_entry = nil

    local memory = state.memory
    assert(memory)

    local commits = 1
    local prefix = ""
    if not memory:update_userdict(entry, commits, prefix) then
        log.error(
            (
                "auto_user_dict_appender: update_userdict failed: "
                .. "namespace=%q, text=%q, custom_code=%q, commits=%d, prefix=%q"
            ):format("user_dict_appender", entry.text, entry.custom_code, commits, prefix)
        )
    end
end

local P = {}

---@param env Env
function P.init(env)
    local rime_config = env.engine.schema.config
    assert(rime_config)
    local context = env.engine.context

    local delimiter = rime_config:get_string("speller/delimiter") or " '"
    local split_code_pattern = "[^" .. utils.escape_for_pattern(delimiter) .. "]+"

    local auto_phrase_enabled = rime_config:get_bool("user_dict_appender/enable_auto_phrase")
    if auto_phrase_enabled == nil then
        auto_phrase_enabled = false
    end

    local user_dict_enabled = rime_config:get_bool("user_dict_appender/enable_user_dict")
    if user_dict_enabled == nil then
        user_dict_enabled = true
    end

    local enabled = auto_phrase_enabled and user_dict_enabled

    ---@type Memory?
    local memory = nil
    ---@type Connection?
    local commit_notifier = nil
    ---@type Connection?
    local update_notifier = nil

    if enabled then
        candidate_code_recorder.enable()
        memory = Memory(env.engine, env.engine.schema, "user_dict_appender")
        commit_notifier = context.commit_notifier:connect(function(ctx)
            commit_handler(ctx, env)
        end)
        update_notifier = context.update_notifier:connect(function(_)
            update_handler(env)
        end)
    end

    env.auto_user_dict_appender_config = {
        split_code_pattern = split_code_pattern,
    }

    env.auto_user_dict_appender_state = {
        memory = memory,
        pending_entry = nil,
        commit_notifier = commit_notifier,
        update_notifier = update_notifier,
    }
end

---@param env Env
function P.fini(env)
    assert(env.auto_user_dict_appender_state)
    assert(env.auto_user_dict_appender_config)

    if env.auto_user_dict_appender_state.memory then
        env.auto_user_dict_appender_state.memory:disconnect()
    end

    if env.auto_user_dict_appender_state.commit_notifier then
        env.auto_user_dict_appender_state.commit_notifier:disconnect()
    end

    if env.auto_user_dict_appender_state.update_notifier then
        env.auto_user_dict_appender_state.update_notifier:disconnect()
    end

    env.auto_user_dict_appender_config = nil
    env.auto_user_dict_appender_state = nil
end

function P.func(_, _)
    return utils.RIME_PROCESS_RESULTS.kNoop
end

return P
