includes("../../../../toolchain/includes/revenant.lua")
-- The air2es target, for a configure of the checkout with --air2es=y and for the project revenant@air2es generates,
-- which has no requirement of its own and names the LLVM of the package's dependency with --air2es_llvm.
option("air2es_llvm", {type = "string", default = "",
    description = "The folder of an installed revenant@llvm with its libraries, for a project that does not require it."})

rule("air2es.llvm")
    on_config(function (target)
        local llvm = target:pkg("llvm")
        local prefix = llvm and llvm:installdir() or get_config("air2es_llvm")
        if prefix and prefix ~= "" then
            target:add("sysincludedirs", path.join(prefix, "include"))
            target:add("linkdirs", path.join(prefix, "lib"))
            target:add("rpathdirs", path.join(prefix, "lib"))
        end
        target:add("defines", "_GNU_SOURCE", "__STDC_CONSTANT_MACROS", "__STDC_FORMAT_MACROS", "__STDC_LIMIT_MACROS")
        target:add("cxxflags", "-fno-rtti")
    end)
rule_end()

target("air2es")
    set_kind("binary")
    set_default(false)
    set_languages("c++20")
    add_rules("air2es.llvm")
    add_files("*.cpp")
    add_packages("llvm")
    add_links("LLVM")
target_end()
