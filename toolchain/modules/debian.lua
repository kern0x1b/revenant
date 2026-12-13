import("lib.detect.find_tool")
import("byteorder")
import("workspace")

local function octal(value, width)
    return string.format("%0" .. (width - 1) .. "o", value) .. "\0"
end

local function header(name, mode, size, typeflag, linkname)
    local prefix = ""
    if #name > 100 then
        local cut = name:sub(1, 155):match(".*()/")
        if not cut or #name - cut > 100 then
            raise("%s is too long a path for a tar header", name)
        end
        prefix, name = name:sub(1, cut - 1), name:sub(cut + 1)
    end
    local fields = {
        name .. string.rep("\0", 100 - #name),
        octal(mode, 8), octal(0, 8), octal(0, 8), octal(size, 12), octal(0, 12),
        "        ",
        typeflag,
        (linkname or "") .. string.rep("\0", 100 - #(linkname or "")),
        "ustar\0", "00",
        "root" .. string.rep("\0", 28), "root" .. string.rep("\0", 28),
        octal(0, 8), octal(0, 8),
        prefix .. string.rep("\0", 155 - #prefix),
        string.rep("\0", 12)
    }
    local block = table.concat(fields)
    local sum = 0
    for index = 1, #block do
        sum = sum + block:byte(index)
    end
    return block:sub(1, 148) .. string.format("%06o", sum) .. "\0 " .. block:sub(157)
end

local function padded(content)
    local remainder = #content % 512
    return remainder == 0 and content or content .. string.rep("\0", 512 - remainder)
end

function tar(members)
    local parts = {}
    for _, member in ipairs(members) do
        if member.directory then
            table.insert(parts, header(member.name, 493, 0, "5"))
        elseif member.link then
            table.insert(parts, header(member.name, 511, 0, "2", member.link))
        else
            table.insert(parts, header(member.name, member.mode, #member.data, "0"))
            table.insert(parts, padded(member.data))
        end
    end
    table.insert(parts, string.rep("\0", 1024))
    return table.concat(parts)
end

function gzip(content)
    local tool = assert(find_tool("gzip"), "gzip is part of macOS; a .deb cannot be written without it")
    local folder = workspace.fresh("gzip")
    local input = path.join(folder, "content")
    local compressed, failure
    try {
        function ()
            io.writefile(input, content, {encoding = "binary"})
            os.vrunv(tool.program, {"-n", "-9", "-f", input})
            compressed = io.readfile(input .. ".gz", {encoding = "binary"})
        end,
        catch {
            function (raised)
                failure = tostring(raised)
            end
        },
        finally {
            function ()
                os.tryrm(folder)
            end
        }
    }
    if failure then
        raise("%s", failure)
    end
    return compressed
end

function tree_members(root)
    local members = {{name = "./", directory = true}}
    local entries = {}
    for _, entry in ipairs(os.filedirs(path.join(root, "**"))) do
        table.insert(entries, path.relative(entry, root))
    end
    byteorder.sort(entries)
    for _, relative in ipairs(entries) do
        local full = path.join(root, relative)
        if os.islink(full) then
            table.insert(members, {name = "./" .. relative, link = os.readlink(full)})
        elseif os.isdir(full) then
            table.insert(members, {name = "./" .. relative .. "/", directory = true})
        else
            local executable = os.isexec(full)
            table.insert(members, {name = "./" .. relative, mode = executable and 493 or 420,
                                   data = io.readfile(full, {encoding = "binary"})})
        end
    end
    return members
end

function installed_size(root)
    local size = 0
    for _, file in ipairs(os.files(path.join(root, "**"))) do
        size = size + os.filesize(file)
    end
    return (size + 1023) // 1024
end

function control_fields(control)
    local text = io.readfile(control):gsub("\n+$", "")
    local fields = {}
    for key, value in text:gmatch("([%a%-]+):[ \t]*([^\n]*)") do
        fields[key] = value
    end
    return fields, text
end

local function appended(fields, text, key, values)
    if not values or #values == 0 then
        return text
    end
    local added = table.concat(values, ", ")
    local lines, found = {}, false
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        if line:startswith(key .. ":") then
            line = line .. ", " .. added
            found = true
        end
        table.insert(lines, line)
    end
    if not found then
        table.insert(lines, key .. ": " .. added)
    end
    fields[key] = fields[key] and (fields[key] .. ", " .. added) or added
    return table.concat(lines, "\n")
end

-- The fields every package carries for its listing in Cydia. A control file that sets one keeps its own value.
local LISTING = {
    {"Maintainer", "kern0x1b"},
    {"Author", "kern0x1b"},
    {"Depiction", "https://kern0x1b.github.io/cydia/depictions/revenant.html"},
}

function control_text(control, version, root, depends)
    local fields, text = control_fields(control)
    text = appended(fields, text, "Depends", depends)
    for _, field in ipairs(LISTING) do
        if not fields[field[1]] then
            text = text .. "\n" .. field[1] .. ": " .. field[2]
            fields[field[1]] = field[2]
        end
    end
    if text:find("\nVersion:") or text:startswith("Version:") or text:find("Installed%-Size:") then
        raise("%s must not carry Version or Installed-Size; the build writes them", control)
    end
    for _, required in ipairs({"Package", "Architecture"}) do
        if not fields[required] then
            raise("%s has no %s field", control, required)
        end
    end
    return fields, text .. "\nVersion: " .. version .. "\nInstalled-Size: " .. installed_size(root) .. "\n"
end

local function restart_lines(processes)
    local lines = {}
    for _, process in ipairs(processes) do
        assert(process:match("^[%w_-]+$"), "%q is not a process name", process)
        table.insert(lines, string.format("killall %s || true", process))
    end
    return lines
end

-- An application's folder in /Applications becomes a symlink into the device root, and the bundle moves to the root.
-- The package is staged with the bundle where it installs (Applications/<Name>.app); the bundle moves to the root's
-- applications folder and the staged path becomes the link. Returns the names of the applications moved.
local function relocate_applications(root)
    local layout = import("apple.device_layout")
    local names = {}
    local folder = path.join(root, layout.system_applications():sub(2))
    for _, bundle in ipairs(os.dirs(path.join(folder, "*.app"))) do
        local name = path.filename(bundle)
        if not os.islink(bundle) then
            if not name:match("^[%w%._%-]+%.app$") then
                raise("%s is not an application bundle name the device accepts: name it Name.app with letters, digits, dots, dashes or underscores", name)
            end
            local target = path.join(layout.within(root, layout.applications()), name)
            os.mkdir(path.directory(target))
            os.mv(bundle, target)
            os.ln(layout.applications() .. "/" .. name, bundle)
            table.insert(names, name)
        end
    end
    return names
end

-- The maintainer scripts that keep each application's link in /Applications right through an install, an upgrade, a
-- failed upgrade and a downgrade. dpkg cannot lay a symlink over a folder it owns, so an upgrade from a package that
-- installed the folder moves the folder aside (preinst), and the new version drops the copy once the link is in place
-- (postinst). A rollback puts the folder back (preinst abort-upgrade, postrm). A downgrade removes the link before the
-- older package unpacks its folder (prerm), since dpkg would otherwise write through the link into the root.
local function link_scripts(names, version)
    local layout = import("apple.device_layout")
    assert(tostring(version):match("^[%w%.%+%-~:]+$"), "%s is not a version a maintainer script can compare", tostring(version))
    local apps = {}
    for _, name in ipairs(names) do
        table.insert(apps, string.format("%s/%s", layout.system_applications(), name))
    end
    local list = table.concat(apps, " ")
    local restore = {
        "restore() {",
        "    if [ -d \"$1.revenant-old\" ]; then",
        "        if [ -L \"$1\" ]; then rm -f \"$1\"; fi",
        "        if [ ! -e \"$1\" ]; then mv \"$1.revenant-old\" \"$1\"; fi",
        "    fi",
        "}",
    }
    local preinst = {}
    table.join2(preinst, restore)
    table.join2(preinst, {
        "case \"$1\" in",
        "    upgrade)",
        string.format("        for app in %s; do", list),
        "            if [ -d \"$app\" ] && [ ! -L \"$app\" ]; then",
        "                rm -rf \"$app.revenant-old\"",
        "                mv \"$app\" \"$app.revenant-old\"",
        "            fi",
        "        done",
        "        ;;",
        "    abort-upgrade)",
        string.format("        for app in %s; do restore \"$app\"; done", list),
        "        ;;",
        "esac",
    })
    local postinst = {
        "case \"$1\" in",
        "    configure)",
        string.format("        for app in %s; do", list),
        "            if [ -L \"$app\" ]; then rm -rf \"$app.revenant-old\"; fi",
        "        done",
        "        su mobile -c uicache",
        "        ;;",
        "esac",
    }
    local postrm = {}
    table.join2(postrm, restore)
    table.join2(postrm, {
        "case \"$1\" in",
        "    failed-upgrade|abort-install|abort-upgrade)",
        string.format("        for app in %s; do restore \"$app\"; done", list),
        "        ;;",
        "esac",
    })
    local prerm = {
        "case \"$1\" in",
        "    upgrade)",
        string.format("        if dpkg --compare-versions \"$2\" lt \"%s\"; then", version),
        string.format("            for app in %s; do", list),
        "                if [ -L \"$app\" ]; then rm -f \"$app\"; fi",
        "            done",
        "        fi",
        "        ;;",
        "esac",
    }
    return {preinst = preinst, postinst = postinst, prerm = prerm, postrm = postrm}
end

-- A maintainer script: the shell, errexit, the lines of its body and a zero exit status.
local function script(body)
    local lines = {"#!/bin/sh", "set -e"}
    table.join2(lines, body)
    table.insert(lines, "exit 0")
    return table.concat(lines, "\n") .. "\n"
end

-- The system partition holds a package's few files; the rest of it belongs under the device root of revenant's files, so
-- a package whose non-exempt files under /usr, /Library or /System are over the budget is refused, and the files are named.
local function check_budget(root)
    local layout = import("apple.device_layout")
    local offending, total = layout.over_budget(root)
    if total > layout.budget() then
        local named = {}
        for _, file in ipairs(offending) do
            table.insert(named, string.format("%s (%d bytes)", file.name, file.size))
        end
        raise("the package puts %d bytes under /usr, /Library or /System, over the %d byte budget: move these under %s, or into the folder of a tweak, preference bundle or launch daemon: %s",
              total, layout.budget(), layout.root(), table.concat(named, ", "))
    end
end

function write(opt)
    local applications = relocate_applications(opt.root)
    check_budget(opt.root)
    local fields, control = control_text(opt.control, opt.version, opt.root, opt.depends)
    local control_members = {{name = "./", directory = true}, {name = "./control", mode = 420, data = control}}
    local script_names = {["./control"] = true}
    local function add_script(name, data)
        if script_names[name] then
            raise("%s is named by both the maintainer scripts and the package options", name:sub(3))
        end
        script_names[name] = true
        table.insert(control_members, {name = name, mode = 493, data = data})
    end
    if opt.scripts and os.isdir(opt.scripts) then
        local names = os.files(path.join(opt.scripts, "*"))
        byteorder.sort(names)
        for _, script in ipairs(names) do
            add_script("./" .. path.filename(script), io.readfile(script, {encoding = "binary"}))
        end
    end
    -- the link steps and the restart of the processes share the postinst; the link steps run first
    local bodies = #applications > 0 and link_scripts(applications, opt.version) or {}
    if opt.restart and #opt.restart > 0 then
        bodies.postinst = bodies.postinst or {}
        table.join2(bodies.postinst, restart_lines(opt.restart))
    end
    for _, name in ipairs({"preinst", "postinst", "prerm", "postrm"}) do
        if bodies[name] then
            add_script("./" .. name, script(bodies[name]))
        end
    end
    local parts = {
        {"debian-binary", "2.0\n"},
        {"control.tar.gz", gzip(tar(control_members))},
        {"data.tar.gz", gzip(tar(tree_members(opt.root)))}
    }
    local output = path.join(opt.outputdir, string.format("%s_%s_%s.deb", fields.Package, opt.version, fields.Architecture))
    local archive = {"!<arch>\n"}
    for _, part in ipairs(parts) do
        local name, data = part[1], part[2]
        table.insert(archive, string.format("%-16s%-12d%-6d%-6d%-8o%-10d`\n", name, 0, 0, 0, 33188, #data))
        table.insert(archive, data)
        if #data % 2 == 1 then
            table.insert(archive, "\n")
        end
    end
    os.mkdir(opt.outputdir)
    io.writefile(output, table.concat(archive), {encoding = "binary"})
    return output
end
