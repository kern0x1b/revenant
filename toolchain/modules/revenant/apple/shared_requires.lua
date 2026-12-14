function lines(sdk)
    local sdk_configs = "{configs = {apple_sdk = \"" .. sdk .. "\"}}"
    local shared_configs = "{configs = {shared = true, apple_sdk = \"" .. sdk .. "\"}}"
    return {
        "add_requireconfs(\"swiftui\", " .. sdk_configs .. ")",
        "add_requireconfs(\"**.swiftui\", " .. sdk_configs .. ")",
        "add_requireconfs(\"swift-crypto\", " .. shared_configs .. ")",
        "add_requireconfs(\"**.swift-crypto\", " .. shared_configs .. ")"}
end
