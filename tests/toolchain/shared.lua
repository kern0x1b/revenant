import("core.package.repository")

function folder(...)
    for _, candidate in ipairs(repository.repositories()) do
        if candidate:name() == "toolchain" then
            return path.join(candidate:directory(), ...)
        end
    end
    raise("the toolchain repository is not registered: the project must add its addon before this test runs")
end
