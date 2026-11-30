---Automatically add new phrases to user dictionaries.
---
---Dependencies:
---  filters:
---    - lua_filter@*wanxiang.candidate_code_recorder*F
---
---This filter (auto_user_dict_appender) must be placed before candidate_code_recorder in the filter list.
---On commit, this filter needs the codes recorded in the previous round when the committed text was being typed,
---while candidate_code_recorder clears them for the next round, so the codes must be read before being cleared.
---
---@author amzxyz
---@author Fidel Yin <fidel.yin@hotmail.com>

---@class AutoUserDictAppenderConfig
---@field split_code_pattern string

---@class AutoUserDictAppenderState
---@field memory Memory?
---
---@field commit_notifier Connection?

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

-- Phrase creation handler.
---@param ctx Context
---@param env Env
local function commit_handler(ctx, env)
    local state = env.auto_user_dict_appender_state
    assert(state)

    if not state.memory then
        return
    end

    local commit_text = ctx:get_commit_text()

    local segments = ctx.composition:toSegmentation():get_segments()
    local segments_count = #segments

    if segments_count <= 1 or utf8.len(commit_text) <= 1 or not is_chinese_phrase(commit_text) then
        return
    end

    local config = env.auto_user_dict_appender_config
    assert(config)

    ---@type string[]
    local codes = {}
    local codes_len = 0

    -- Walk all segments and collect their codes.
    for _, seg in ipairs(segments) do
        local cand = seg and seg:get_selected_candidate()
        local code = cand and candidate_code_recorder.get(cand.text)
        if not code then
            return
        end

        for part in code:gmatch(config.split_code_pattern) do
            codes_len = codes_len + 1
            codes[codes_len] = part
        end
    end
    if codes_len == 0 then
        return
    end

    -- Number of code pieces must equal the number of characters in commit_text.
    local total_chars = utf8.len(commit_text)
    if codes_len ~= total_chars then
        return
    end

    local code = table.concat(codes, " ")
    local entry = utils.make_dict_entry(commit_text, code)
    local commits = 1
    local prefix = ""
    if not state.memory:update_userdict(entry, commits, prefix) then
        log.error(
            (
                "auto_user_dict_appender: update_userdict failed: "
                .. "namespace=%q, text=%q, custom_code=%q, commits=%d, prefix=%q"
            ):format("user_dict_appender", entry.text, entry.custom_code, commits, prefix)
        )
    end
end

local F = {}

---@param env Env
function F.init(env)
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

    if enabled then
        candidate_code_recorder.enable()
        -- On commit, the multiple memories of a user dictionary commit its pending transaction and open a new one in
        -- their creation order. Backspace right after the commit reverts only the last pending transaction.
        -- Creating this memory at filter initialization after all translators, makes it the last created one, so that
        -- Backspace reverts the created phrase.
        memory = Memory(env.engine, env.engine.schema, "user_dict_appender")
        commit_notifier = context.commit_notifier:connect(function(ctx)
            commit_handler(ctx, env)
        end)
    end

    env.auto_user_dict_appender_config = {
        split_code_pattern = split_code_pattern,
    }

    env.auto_user_dict_appender_state = {
        memory = memory,
        commit_notifier = commit_notifier,
    }
end

---@param env Env
function F.fini(env)
    assert(env.auto_user_dict_appender_state)
    assert(env.auto_user_dict_appender_config)

    if env.auto_user_dict_appender_state.memory then
        env.auto_user_dict_appender_state.memory:disconnect()
    end

    if env.auto_user_dict_appender_state.commit_notifier then
        env.auto_user_dict_appender_state.commit_notifier:disconnect()
    end

    env.auto_user_dict_appender_config = nil
    env.auto_user_dict_appender_state = nil
end

---@param input Translation
function F.func(input, _)
    for cand in input:iter() do
        yield(cand)
    end
end

---@return boolean
function F.tags_match(_, _)
    ---The filter leaves candidates untouched, so skip it for every segment.
    return false
end

return F
