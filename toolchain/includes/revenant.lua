-- Makes the revenant toolchain visible to the including project: its modules, its toolchains and its rules.
-- Every project that uses the revenant rules or toolchains includes this file once, with its own relative path,
-- instead of naming an addon: `includes("<path to toolchain>/includes/revenant.lua")`.
local toolchain = path.join(os.scriptdir(), "..")
add_moduledirs(path.join(toolchain, "modules"))
add_toolchaindirs(path.join(toolchain, "toolchains"))
for _, name in ipairs({"app", "apple-ios", "check", "daemon", "library", "macro", "rn-codegen", "rust", "swift", "tweak"}) do
    includes(path.join(toolchain, "rules", name))
end
