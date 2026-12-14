import("bundle")
import("shared_runtime")

function publish(package, opt)
    assert(package:policy("package.strict_compatibility") == true,
           package:name() .. " is shipped under a name made of its key: declare set_policy(\"package.strict_compatibility\", true), otherwise two builds over different dependencies have one name")
    local name = shared_runtime.package_name(opt.kind, shared_runtime.identity(package))
    local folder = shared_runtime.folder_of(name)
    local leaf = path.filename(opt.library)
    bundle.retarget({opt.library}, {[opt.library] = folder .. "/" .. leaf}, {home = folder .. "/"})
    local needed = shared_runtime.package_name(opt.needs.kind, shared_runtime.identity(opt.needs.package))
    shared_runtime.stage({packages = {{name = name, version = shared_runtime.package_version(shared_runtime.identity(package)),
                                       title = opt.title .. " " .. shared_runtime.identity(package):sub(1, 8), description = opt.description,
                                       depends = {string.format("%s (= %s)", needed, shared_runtime.package_version(shared_runtime.identity(opt.needs.package)))},
                                       libraries = {}, extra = {{source = opt.library, leaf = leaf}}}},
                          root = path.join(package:installdir("share"), "root"),
                          metadata = path.join(package:installdir("share"), "shared-packages"), strip = {"-x"}})
    package:setenv("REVENANT_SHARED_PACKAGE", name .. "=" .. needed)
end
