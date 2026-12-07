---Retrieve user-created phrases.
---
---Dependencies:
---  translators:
---    - script_translator@user_dict_appender
---
---This translator (user_dict_translator) must be placed before script_translator@user_dict_appender in the translator
---list.
---Both translators share the user dictionary, and this translator leaves learning committed user phrases to
---user_dict_appender. On commit, the memories of a user dictionary each commit the pending transaction and open a new
---one in their creation order, and Backspace right after the commit reverts only the last one. Placed after this
---translator, user_dict_appender opens the last transaction and learns in it, so Backspace reverts the learning.
---
---@author Fidel Yin <fidel.yin@hotmail.com>

---@class UserDictTranslatorState
---@field translator ScriptTranslator

---@diagnostic disable-next-line: duplicate-type
---@class Env
---@field user_dict_translator_state UserDictTranslatorState?

local T = {}

---@param env Env
function T.init(env)
    local translator =
        assert(Component.ScriptTranslator(env.engine, env.engine.schema, "user_dict", "script_translator"))

    -- A memory learns committed phrases of its own language, and this translator and user_dict_appender share the
    -- language name of the user dictionary, so every committed user phrase would be learned twice, once by each.
    -- Leave learning to user_dict_appender only, so that each commit is learned once in the last transaction.
    translator:set_memorize_callback(function(_, _)
        return false
    end)

    env.user_dict_translator_state = {
        translator = translator,
    }
end

---@param env Env
function T.fini(env)
    local state = env.user_dict_translator_state
    assert(state)
    state.translator:disconnect()
    env.user_dict_translator_state = nil
end

---@param input string
---@param segment Segment
---@param env Env
function T.func(input, segment, env)
    local state = env.user_dict_translator_state
    assert(state)

    local translator = state.translator

    local user_dict = translator.user_dict
    if not user_dict or not user_dict.loaded then
        return
    end

    -- Skip if the user dictionary contains no entries.
    -- Flush pending learning before probing, as native Query does before matching.
    translator:finish_session()
    if user_dict:lookup_words("", true, 1).exhausted then
        return
    end

    local translation = translator:query(input, segment)
    if not translation then
        return
    end

    for cand in translation:iter() do
        if cand.type == "user_phrase" then
            yield(cand)
        end
    end
end

return T
