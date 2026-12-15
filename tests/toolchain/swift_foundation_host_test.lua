function failures(opt)
    local found = {}
    local project = import("core.project.project")
    local collections = project.required_package("swift-collections"):installdir()
    local icu = project.required_package("swift-foundation-icu"):installdir()
    local syntax = project.required_package("swift-syntax"):installdir()
    local expected = {
        {path.join(collections, "lib", "swift", "macosx", "_FoundationCollections.swiftmodule"), "the host build of swift-collections has no _FoundationCollections module"},
        {path.join(icu, "lib", "swift_static", "macosx", "lib_FoundationICU.a"), "the host build of swift-foundation-icu has no lib_FoundationICU.a"},
        {path.join(syntax, "build", "cmake", "modules", "SwiftSyntaxConfig.cmake"), "the host build of swift-syntax has no SwiftSyntaxConfig.cmake for SwiftSyntax_DIR"},
    }
    for _, entry in ipairs(expected) do
        if not os.exists(entry[1]) then
            table.insert(found, entry[2] .. " (" .. entry[1] .. ")")
        end
    end
    return found
end
