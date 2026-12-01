-- The image of Apple's Metal toolchain which the package installs. It is not fetched: it is exported from Xcode on the
-- machine, with `xcodebuild -downloadComponent MetalToolchain -exportPath FOLDER`, and named by an environment variable.
function pin()
    return {
        version = "27B47",
        metal = "32023.922",
        sha256 = "9a7f61869f1ec662b69634db473f81d7b18f947e9cd81601d4b2825f903b6265",
        environment = "REVENANT_METAL_TOOLCHAIN_DMG"
    }
end

-- The image `dmg` names, or an error which says what is missing.
function verified(dmg)
    local image = pin()
    local wanted = "the exported MetalToolchain " .. image.version .. " .dmg, sha256 " .. image.sha256
    if not dmg or dmg == "" then
        raise("metal-toolchain: set " .. image.environment .. " to " .. wanted)
    end
    if not os.isfile(dmg) then
        raise("metal-toolchain: " .. dmg .. " is not a file; " .. image.environment .. " names " .. wanted)
    end
    local digest = hash.sha256(dmg)
    if digest ~= image.sha256 then
        raise("metal-toolchain: " .. dmg .. " is not the pinned image (sha256 " .. digest .. "); it takes " .. wanted)
    end
    return dmg
end
