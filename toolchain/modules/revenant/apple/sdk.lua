function developer(installdir)
    if not installdir then
        return nil
    end
    return path.join(installdir, "Developer.app", "Contents", "Developer")
end

function apple_sdk_release()
    return "26.2"
end

local identity_memo = {}

function sdk_identity(sdk)
    local retention = import("revenant.retention", {anonymous = true})
    local real = retention.real_path(sdk)
    if identity_memo[real] == nil then
        local lines = {}
        for _, file in ipairs(os.files(path.join(real, "**"))) do
            local content = os.islink(file) and ("link " .. os.readlink(file)) or hash.sha256(file)
            table.insert(lines, path.relative(file, real) .. "=" .. content)
        end
        table.sort(lines)
        identity_memo[real] = string.sub(hash.strhash128(table.concat(lines, "\n")), 1, 32)
    end
    return identity_memo[real]
end

function folder(installdir, release)
    local root = developer(installdir)
    if not root then
        return nil
    end
    return path.join(root, "Platforms", "iPhoneOS.platform", "Developer", "SDKs", "iPhoneOS" .. release .. ".sdk")
end
