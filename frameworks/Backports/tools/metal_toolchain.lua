import("core.project.config")
import("core.project.project")

-- The folder of metal and metallib in revenant@metal-toolchain, which the configure installs from the pinned image.
function bin()
    config.load()
    local package = project.required_package("metal-toolchain")
    if not package then
        raise("metal-toolchain: set REVENANT_METAL_TOOLCHAIN_DMG to the exported MetalToolchain .dmg and configure " ..
              "with `./xmakew f --metal_toolchain=y`")
    end
    return path.join(package:installdir(), "usr", "bin")
end
