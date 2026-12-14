local function package(name, envs, links)
    return {name = function () return name end, envs = function () return envs end, get = function (_, key)
        if key == "links" then
            return links
        end
    end}
end

local function target(packages)
    return {name = function () return "App" end, pkgs = function () return packages end, pkg = function (_, name) return packages[name] end}
end

function failures(opt)
    local found = {}
    local linking = import("apple.linking", {rootdir = opt.modules, anonymous = true})
    local embedded = import("apple.embedded", {rootdir = opt.modules, anonymous = true})

    local first = linking.link_first_libraries(target({
        backports = package("backports", {REVENANT_LINK_FIRST = "1"}, {"FoundationBackports", "UIKitBackports"}),
        other = package("other", {}, {"Other"}),
        tool = package("tool", {REVENANT_LINK_FIRST = "1"}, {"Tool"}),
    }))
    if table.concat(first, ",") ~= "FoundationBackports,Tool,UIKitBackports" then
        table.insert(found, "the libraries of every package with REVENANT_LINK_FIRST go first, and no other: " .. table.concat(first, ","))
    end
    if #linking.link_first_libraries(target({other = package("other", {}, {"Other"})})) ~= 0 then
        table.insert(found, "a target without a package of REVENANT_LINK_FIRST has no library to link first")
    end

    local orders = linking.link_orders({"FoundationBackports"}, {"FoundationBackports", "c++", "apple-compat"})
    if #orders ~= 2 or orders[1][1] ~= "FoundationBackports" or orders[1][2] ~= "c++" or orders[2][2] ~= "apple-compat" then
        table.insert(found, "each library that goes first is ordered before every other library of the link, and not before itself")
    end

    local app = target({["swift-runtime"] = package("swift-runtime", {}, {})})
    local refused = ""
    try {
        function () embedded.libraries(app, {}, {"swift-runtime"}) end,
        catch {
            function (raised)
                refused = tostring(raised)
            end
        }
    }
    if not refused:find("names revenant.embed swift-runtime, which the target does not require as a package an application can carry", 1, true) then
        table.insert(found, "a package without REVENANT_EMBEDDABLE is refused by revenant.embed: " .. refused)
    end
    local carried, taken = embedded.libraries(target({cryptokit = package("cryptokit", {REVENANT_EMBEDDABLE = "1"}, {})}),
                                              {{name = "cryptokit", alias = "cryptokit", root = path.join(opt.modules, "missing")}}, {"cryptokit"})
    if #carried ~= 0 or not taken.cryptokit then
        table.insert(found, "a package with REVENANT_EMBEDDABLE is carried by revenant.embed")
    end
    return found
end
