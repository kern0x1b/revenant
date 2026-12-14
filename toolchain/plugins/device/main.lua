import("core.base.option")
import("revenant.device")
import("revenant.packaging")

local function report_runtimes(problems, warnings)
    for _, warning in ipairs(warnings) do
        wprint("%s", warning)
    end
    if #problems > 0 then
        raise("the packages on the phone link a Swift runtime that is not the one they are loaded with:\n  %s", table.concat(problems, "\n  "))
    end
end

function main()
    local action = option.get("action")
    if action == "list" then
        for _, found in ipairs(device.attached()) do
            print("%s  %s  iOS %s  tunnel %s  %s", found.udid, found.product, found.release, found.port or "none",
                  found.lease and string.format("held by %s until %s", found.lease.holder, os.date("%H:%M:%S", found.lease.expires)) or "free")
        end
        return
    end
    local settings = device.bind(os.projectdir(), option.get("device"))
    local arguments = table.concat(option.get("arguments") or {}, " ")
    if action == "claim" then
        local holder = device.holder_name(option.get("holder"))
        local expires = device.claim(settings, holder, tonumber(option.get("minutes")))
        cprint("${bright green}claimed${clear} %s for %s until %s", settings.udid, holder, os.date("%H:%M:%S", expires))
    elseif action == "release" then
        local holder = device.holder_name(option.get("holder"))
        if device.wipe_scratch(settings, holder) then
            cprint("erased %s on the phone", device.scratch(holder))
        end
        device.release(settings, holder)
        cprint("${bright green}released${clear} %s", settings.udid)
    elseif action == "where" then
        print(device.where(settings))
    elseif action == "run" then
        if arguments == "" then
            raise("xmake device run needs a command")
        end
        device.run(settings, arguments)
    elseif action == "log" then
        device.log(settings, tonumber(option.get("seconds")), arguments)
    elseif action == "install" then
        local refreshed = false
        local installed_names = {}
        local written_packages = packaging.write()
        local conflicts = {}
        for _, written in ipairs(written_packages) do
            if written.stage then
                table.join2(conflicts, device.identity_conflicts(settings, written.stage))
            end
        end
        if #conflicts > 0 then
            raise(table.concat(conflicts, "; "))
        end
        for _, written in ipairs(written_packages) do
            local folder = device.staging()
            device.run(settings, "mkdir -p " .. folder)
            local remote = folder .. "/" .. path.filename(written.deb)
            device.copy(settings, written.deb, remote)
            device.run(settings, string.format("dpkg -i %s; status=$?; rm -f %s; [ $status -eq 0 ]", remote, remote))
            cprint("${bright green}installed${clear} %s on %s", path.filename(written.deb), device.where(settings))
            table.insert(installed_names, (path.filename(written.deb):gsub("_.*", "")))
            refreshed = refreshed or (written.stage and os.isdir(path.join(written.stage, "Applications")))
        end
        if refreshed then
            device.run(settings, "su mobile -c uicache")
        end
        report_runtimes(device.runtime_audit(settings, installed_names))
    elseif action == "runtimes" then
        report_runtimes(device.runtime_audit(settings))
    elseif action == "uninstall" then
        if arguments == "" then
            raise("xmake device uninstall needs the packages to remove")
        end
        device.run(settings, device.uninstall_command(option.get("arguments"), {keep = option.get("keep")}))
    else
        raise("xmake device takes install, uninstall, runtimes, log, run, where, list, claim or release")
    end
end
