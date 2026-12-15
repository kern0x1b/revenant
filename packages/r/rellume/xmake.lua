package("rellume")
    set_homepage("https://github.com/aengelke/rellume")
    set_description("Rellume, the machine code to LLVM IR lifter xlate is built on: aengelke's tree at a commit, its AArch64 front end only, with our fixes as commits of revenant-ios/rellume")
    set_license("LGPL-2.1-or-later")

    add_urls("https://github.com/revenant-ios/rellume/archive/758e01de5b5c7c26290e511ca87a25e12adff692.tar.gz")
    add_versions("2026.09.10", "37717c9941373988af647ffe08200547982b5c6c9b6209e37d8a4fbe9b9c047a")

    add_configs("llvm", {description = "The version of revenant's llvm package, with its libraries, that rellume is built against.", default = "23.1.4", type = "string"})

    add_deps("revenant@farmdec 2022.02.08", {alias = "farmdec"})
    add_deps("xmake-repo@zstd v1.5.7", {alias = "zstd", configs = {shared = false}})
    on_load(function (package)
        package:add("deps", "xmake-repo@llvm " .. package:config("llvm"), {alias = "llvm"})
    end)
    add_configs("shared", {description = "Build rellume as a shared library, which its licence asks of a program that links it.", default = true, type = "boolean", readonly = true})
    add_links("rellume")
    add_includedirs("include", "include/rellume")

    on_install("macosx", function (package)
        import("core.base.json")
        local llvm = package:dep("llvm"):installdir()

        local function cpustruct(input, output, private)
            local entries = json.loadfile(input)
            local offset = 0
            for _, entry in ipairs(entries) do
                if offset % entry.size ~= 0 then
                    raise("misaligned cpu struct entry at offset %d in %s", offset, input)
                end
                entry.offset = offset
                offset = offset + entry.size
            end
            local macros
            if private then
                macros = {{"RELLUME_MAPPED_REG", function (entry) return entry.reg end, function (entry)
                              return format("RELLUME_MAPPED_REG(%s, %d, ArchReg::%s, Facet::%s)", entry.name:upper(), entry.offset, entry.reg[1], entry.reg[2])
                          end},
                          {"RELLUME_NAMED_REG", function (entry) return entry.name end, function (entry)
                              return format("RELLUME_NAMED_REG(%s, %s, %d, %d)", entry.name, entry.name:upper(), entry.size, entry.offset)
                          end}}
            else
                macros = {{"RELLUME_PUBLIC_REG", function (entry) return entry.reg and entry.export end, function (entry)
                              return format("RELLUME_PUBLIC_REG(%s, %s, %d, %d)", entry.name, entry.name:upper(), entry.size, entry.offset)
                          end}}
            end
            local lines = {}
            for _, macro in ipairs(macros) do
                table.insert(lines, "#ifdef " .. macro[1])
                for _, entry in ipairs(entries) do
                    if macro[2](entry) then
                        table.insert(lines, macro[3](entry))
                    end
                end
                table.insert(lines, "#endif")
            end
            io.writefile(output, table.concat(lines, "\n") .. "\n")
        end
        local generated = path.join("generated", "rellume")
        os.mkdir(generated)
        cpustruct("data/rellume/cpustruct-aarch64.json", path.join(generated, "cpustruct-aarch64.inc"), false)
        cpustruct("data/rellume/cpustruct-aarch64.json", path.join(generated, "cpustruct-aarch64-private.inc"), true)

        local llvm_config = path.join(llvm, "bin", "llvm-config")
        local archives = {}
        for _, file in ipairs(os.iorunv(llvm_config, {"--link-static", "--libfiles", "core", "support", "analysis", "transformutils", "aarch64disassembler", "aarch64utils"}):trim():split("%s+")) do
            table.insert(archives, '"' .. file .. '"')
        end
        local system_links = {}
        for _, flag in ipairs(os.iorunv(llvm_config, {"--link-static", "--system-libs"}):trim():split("%s+")) do
            if flag:startswith("-l") then
                table.insert(system_links, '"' .. flag:sub(3) .. '"')
            elseif path.filename(flag) == "libzstd.a" then
                table.insert(archives, '"' .. package:dep("zstd"):installdir("lib", "libzstd.a") .. '"')
            else
                raise("unexpected llvm-config system library %s", flag)
            end
        end
        local generated_xmake = [[
add_rules("mode.release")
option("llvm")
    set_default("")
    set_showmenu(true)
option_end()
option("farmdec")
    set_default("")
    set_showmenu(true)
option_end()
target("rellume")
    set_kind("shared")
    set_languages("c++17")
    add_files("src/basicblock.cc", "src/callconv.cc", "src/facet.cc", "src/function.cc", "src/lldecoder.cc",
              "src/lifter-base.cc", "src/regfile.cc", "src/rellume.cc", "src/a64/main.cc", "src/a64/simd.cc")
    add_includedirs("include", "generated", "src")
    add_sysincludedirs("$(llvm)/include", "$(farmdec)/include")
    add_linkdirs("$(farmdec)/lib")
    add_links("farmdec")
    add_ldflags("-fuse-ld=lld")
    add_shflags("-fuse-ld=lld")
    add_shflags(ARCHIVES)
    add_syslinks(SYSTEM_LINKS)
    add_defines("RELLUME_WITH_AARCH64")
    add_cxflags("-fvisibility=hidden", "-fno-exceptions", "-fno-unwind-tables", "-fno-rtti")
    add_headerfiles("include/rellume/rellume.h", "generated/rellume/cpustruct-aarch64.inc", {prefixdir = "rellume"})
]]
        io.writefile("xmake.lua", (generated_xmake:gsub("ARCHIVES", table.concat(archives, ", ")):gsub("SYSTEM_LINKS", table.concat(system_links, ", "))))
        import("package.tools.xmake").install(package, {"--cc=" .. path.join(llvm, "bin", "clang"), "--cxx=" .. path.join(llvm, "bin", "clang++"), "--ld=" .. path.join(llvm, "bin", "clang++"), "--sh=" .. path.join(llvm, "bin", "clang++"), llvm = llvm, farmdec = package:dep("farmdec"):installdir()})
        os.cp("LICENSE", package:installdir("licenses") .. "/")
    end)

    on_test(function (package)
        assert(os.isfile(path.join(package:installdir("lib"), "librellume.dylib")))
        assert(package:has_cincludes({"rellume/rellume.h", "cpustruct-aarch64.inc"},
                                     {configs = {includedirs = path.join(package:dep("llvm"):installdir(), "include")}}))
    end)
