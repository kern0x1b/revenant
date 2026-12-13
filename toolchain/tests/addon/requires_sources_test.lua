import("fixtures")

local RECIPE = [[
package("fakefix")
    set_kind("library")
    set_description("requires sources test")
    add_urls("file://%s")
    add_versions("1.0", "%s")
    add_patches("1.0", "patches/p.patch", "%s")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe, its patches and its port folder.", default = fakefix_sources_digest, type = "string", readonly = true})
    on_install(function (package)
        os.cp("a.txt", package:installdir())
        io.writefile(path.join(package:installdir(), "digest.txt"), "fakefix:" .. package:config("sources"))
    end)
]]

local PLAIN = [[
package("fakeplain")
    set_kind("library")
    set_description("requires sources test, with no patch")
    add_urls("file://%s")
    add_versions("1.0", "%s")
    on_install(function (package)
        os.cp("a.txt", package:installdir())
    end)
]]

local PORTED = [[
package("fakeport")
    set_kind("library")
    set_description("requires sources test, with the digest of its sources in its port folder and a dependency")
    add_urls("file://%s")
    add_versions("1.0", "%s")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe.", default = fakeport_sources_digest, type = "string", readonly = true})
    add_deps("fakedep")
    on_install(function (package)
        os.cp("a.txt", package:installdir())
        io.writefile(path.join(package:installdir(), "digest.txt"), "fakeport:" .. package:config("sources"))
    end)
]]

local DEPENDED = [[
package("fakedep")
    set_kind("library")
    set_description("requires sources test, the dependency of a package whose digest is in its port folder")
    add_urls("file://%s")
    add_versions("1.0", "%s")
    includes(path.join(os.scriptdir(), "port", "digest.lua"))
    add_configs("sources", {description = "The digest of this recipe.", default = fakedep_sources_digest, type = "string", readonly = true})
    on_install(function (package)
        os.cp("a.txt", package:installdir())
        io.writefile(path.join(package:installdir(), "digest.txt"), "fakedep:" .. package:config("sources"))
    end)
]]

local PROJECT = [[
add_repositories("expo %s")
add_requires("fakefix 1.0", "fakeplain 1.0", "fakeport 1.0")
target("t")
    set_kind("phony")
    add_packages("fakefix", "fakeplain", "fakeport")
]]

local function patch(content)
    return string.format([[
diff --git a/a.txt b/a.txt
--- a/a.txt
+++ b/a.txt
@@ -1 +1 @@
-base
+%s
]], content)
end

local function origin(folder)
    local repository = path.join(folder, "origin.git")
    os.mkdir(repository)
    io.writefile(path.join(repository, "a.txt"), "base\n")
    local git = function (arguments) os.vrunv("git", table.join({"-C", repository}, arguments)) end
    git({"init", "-q"})
    git({"add", "-A"})
    git({"-c", "user.name=revenant", "-c", "user.email=revenant@example.invalid", "commit", "-q", "-m", "release"})
    return repository, os.iorunv("git", {"-C", repository, "rev-parse", "HEAD"}):trim()
end

function failures(opt)
    local found = {}
    local folder = fixtures.scratch()
    local repository, commit = origin(folder)
    local repo = path.join(folder, "repo")
    local project = path.join(folder, "project")
    local global = path.join(folder, "global")
    local recipedir = path.join(repo, "packages", "f", "fakefix")
    local patchfile = path.join(recipedir, "patches", "p.patch")
    os.mkdir(path.join(recipedir, "patches"))
    os.mkdir(project)
    io.writefile(path.join(project, "xmake.lua"), "includes(\"pins.lua\")\n" .. string.format(PROJECT, repo))
    io.writefile(path.join(project, "pins.lua"), "root_pin = \"1\"\n")
    local plaindir = path.join(repo, "packages", "f", "fakeplain")
    os.mkdir(plaindir)
    io.writefile(path.join(plaindir, "xmake.lua"), string.format(PLAIN, repository, commit))

    local digest = import("digest", {rootdir = opt.modules, anonymous = true})
    -- the digests are the generator's own output over the fixture's files, as recipe_digests writes them
    local function regenerate()
        for _, recipe in ipairs(digest.recipes(repo, {explicit = false})) do
            if recipe.folder:startswith("packages/f/") then
                os.mkdir(path.join(repo, recipe.folder, "port"))
                io.writefile(path.join(repo, recipe.folder, "port", "digest.lua"), digest.digest_file(recipe, digest.recipe_digest(repo, recipe)))
            end
        end
    end

    local function publish(content)
        io.writefile(patchfile, patch(content))
        io.writefile(path.join(recipedir, "xmake.lua"), string.format(RECIPE, repository, commit, hash.sha256(patchfile)))
        regenerate()
    end

    local portdir = path.join(repo, "packages", "f", "fakeport")
    local depdir = path.join(repo, "packages", "f", "fakedep")
    os.mkdir(path.join(portdir, "port"))
    os.mkdir(path.join(depdir, "port"))
    io.writefile(path.join(portdir, "xmake.lua"), string.format(PORTED, repository, commit))
    io.writefile(path.join(depdir, "xmake.lua"), string.format(DEPENDED, repository, commit))

    local function publish_digests(own, dependency)
        io.writefile(path.join(portdir, "port", "input.txt"), own)
        io.writefile(path.join(depdir, "port", "input.txt"), dependency)
        regenerate()
    end

    local function digest_of(dir)
        return io.readfile(path.join(dir, "port", "digest.lua")):match('= "(.-)"')
    end

    -- xmakew's configure: a clean configure when a recipe digest changed since the last one that succeeded
    -- (toolchain/tools/recipe_stamp.lua), and a plain configure otherwise. wrapped = false is the plain one.
    local helper = path.join(opt.modules, "..", "tools", "recipe_stamp.lua")
    local stamp = path.join(folder, "digests.stamp")
    local function configure(wrapped)
        local args = {"f", "-y", "-P", project}
        if wrapped ~= false and os.execv(os.programfile(), {"lua", helper, "check", repo, stamp}, {try = true}) ~= 0 then
            table.insert(args, "-c")
        end
        os.vrunv(os.programfile(), args, {curdir = project, envs = {XMAKE_GLOBALDIR = global, XMAKE_ADDONS_SOURCEDIRS = "{}"}})
        if wrapped ~= false then
            os.vrunv(os.programfile(), {"lua", helper, "record", repo, stamp})
        end
    end

    local function installed_with(content)
        for _, file in ipairs(os.files(path.join(global, "**", "a.txt"))) do
            if not file:find("/source/", 1, true) and io.readfile(file):trim() == content then
                return true
            end
        end
        return false
    end

    local function installed_digest(name, value)
        for _, file in ipairs(os.files(path.join(global, "**", "digest.txt"))) do
            if not file:find("/source/", 1, true) and io.readfile(file):trim() == name .. ":" .. value then
                return true
            end
        end
        return false
    end

    publish("patched-1")
    publish_digests("port-1", "dependency-1")
    configure()
    if not installed_with("patched-1") then
        table.insert(found, "the first configure installs the package with the patch it names")
    end
    if not installed_digest("fakeport", digest_of(portdir)) or not installed_digest("fakedep", digest_of(depdir)) then
        table.insert(found, "the first configure installs the packages with the digests their port folders name")
    end

    publish("patched-2")
    configure()
    if not installed_with("patched-2") then
        table.insert(found, "a changed patch is installed by the next configure, without cleaning the configuration")
    end

    publish_digests("port-2", "dependency-1")
    configure()
    if not installed_digest("fakeport", digest_of(portdir)) then
        table.insert(found, "a changed file of the port folder of a required package is installed by the next configure, without cleaning the configuration")
    end

    publish_digests("port-2", "dependency-2")
    configure()
    if not installed_digest("fakedep", digest_of(depdir)) then
        table.insert(found, "a changed file of the port folder of a package a required package depends on is installed by the next configure, without cleaning the configuration")
    end

    configure()

    -- The standard path: a changed file of the root project makes xmake reconfigure, and the configure
    -- reinstalls the packages whose configs changed.
    publish_digests("port-3", "dependency-2")
    io.writefile(path.join(project, "pins.lua"), "root_pin = \"2\"\n")
    configure(false)
    if not installed_digest("fakeport", digest_of(portdir)) then
        table.insert(found, "a changed file of the root project makes the standard configure reinstall the package with its new digest")
    end

    -- The xmakew path: a changed recipe digest alone is installed by the clean configure.
    publish_digests("port-4", "dependency-2")
    configure()
    if not installed_digest("fakeport", digest_of(portdir)) then
        table.insert(found, "a changed recipe digest alone is installed by the configure of xmakew, which is clean when a digest changed")
    end

    -- xmakew itself, with -P as every caller passes it. The digests it compares are the checkout's, so the record is
    -- written from the checkout; REVENANT_RECIPE_STAMP moves only where the record lives, not the checkout's own record.
    -- Current record: no -c. A record that differs from the digests (a recipe changed since): -c, which the bug left out.
    local checkout = path.join(opt.modules, "..", "..")
    local wrapper = path.join(checkout, "xmakew")
    local wrapped_stamp = path.join(folder, "xmakew.stamp")
    local function trace()
        -- a project folder that does not exist: xmake stops at once, and the trace has the arguments xmakew passes
        local output = os.iorunv("sh", {"-c", string.format("REVENANT_RECIPE_STAMP='%s' sh -x '%s' f -P '%s' 2>&1; true", wrapped_stamp, wrapper, path.join(folder, "no-project"))})
        return output:find("set %-%- [^\n]*%s%-c\n") ~= nil
    end
    os.vrunv(os.programfile(), {"lua", path.join(opt.modules, "..", "tools", "recipe_stamp.lua"), "record", checkout, wrapped_stamp})
    if trace() then
        table.insert(found, "xmakew adds -c although the record holds the current digests of the checkout")
    end
    io.writefile(wrapped_stamp, "a record of other digests\n")
    if not trace() then
        table.insert(found, "xmakew with -P must add -c when the recorded digests differ: it did not")
    end

    os.tryrm(folder)
    return found
end
