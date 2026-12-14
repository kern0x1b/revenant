package("emulator-guest")
    set_homepage("https://github.com/revenant-ios/revenant/tree/main/toolchain")
    set_description("revenant-runner, the daemon that starts a test inside an emulated device and writes its verdict, and revenant-sblaunch, which has SpringBoard launch an application, and revenant-shot, which writes the screen as a PNG, built by Revenant's own rules for the port's architecture and minimum release")
    set_license("MIT")

    local digests = {}
    local sources = os.files(path.join(os.scriptdir(), "..", "..", "..", "toolchain", "src", "guest", "*"))
    table.sort(sources)
    for _, file in ipairs(sources) do
        table.insert(digests, path.filename(file) .. "=" .. hash.sha256(file))
    end
    add_configs("sources", {description = "The digest of the guest programs' sources, so a changed source is a different package.", default = hash.strhash128(table.concat(digests, ";")), type = "string", readonly = true})

    on_install("iphoneos", function (package)
        local toolchain = assert(package:toolchains(), "emulator-guest is built with the apple-ios toolchain")[1]
        toolchain:load()
        local root = path.translate(path.join(package:scriptdir(), "..", "..", ".."))
        local recipes = import("revenant.package_recipes", {anonymous = true})
        local project = path.join(recipes.build_folder(package), "guest")
        os.mkdir(project)
        io.writefile(path.join(project, "xmake.lua"), table.concat({
            "add_repositories(\"revenant " .. root .. "\")",
            "includes(\"" .. path.join(root, "toolchain") .. "\")",
            "set_config(\"apple_minimum\", \"" .. toolchain:config("deployment") .. "\")",
            "includes(\"" .. path.join(root, "toolchain", "includes", "apple-ios") .. "\")",
            "option(\"component\", {type = \"string\", default = \"\"})",
            "includes(\"" .. path.join(root, "toolchain", "src", "guest") .. "\")",
            "set_defaultplat(\"iphoneos\")",
            "set_defaultarchs(\"iphoneos|" .. package:arch() .. "\")",
            ""}, "\n"))
        os.vrunv(os.programfile(), {"f", "-P", project, "-p", "iphoneos", "-a", package:arch(), "-m", "release", "-y"}, {curdir = project})
        os.vrunv(os.programfile(), {"build", "-P", project, "-y", "revenant-runner", "revenant-sblaunch", "revenant-shot"}, {curdir = project, envs = {REVENANT_RELEASE = "1"}})
        os.vrunv(os.programfile(), {"install", "-P", project, "-y", "-o", package:installdir(), "revenant-runner", "revenant-sblaunch", "revenant-shot"}, {curdir = project})
        os.vcp(import("revenant.data", {anonymous = true}).licence(), package:installdir("licenses"))
    end)
