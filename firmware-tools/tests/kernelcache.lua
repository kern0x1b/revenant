import("core.project.config")

local KEY = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"
local IV = "f0e1d2c3b4a5968778695a4b3c2d1e0f"

local function adler32(data)
    local a, b = 1, 0
    for index = 1, #data do
        a = (a + data:byte(index)) % 65521
        b = (b + a) % 65521
    end
    return (b << 16) | a
end

local function container(plain, stream)
    local padding = string.rep("\0", 8)
    return "complzss" .. string.pack(">I4I4I4I4", adler32(plain), #plain, #stream, 1) .. padding .. stream
end

local function img3(folder, payload)
    local padded = payload .. string.rep("\0", (16 - #payload % 16) % 16)
    local plainfile = path.join(folder, "payload.bin")
    local cipherfile = path.join(folder, "payload.enc")
    io.writefile(plainfile, padded, {encoding = "binary"})
    os.vrunv("openssl", {"enc", "-aes-256-cbc", "-nopad", "-K", KEY, "-iv", IV, "-in", plainfile, "-out", cipherfile})
    local cipher = io.readfile(cipherfile, {encoding = "binary"})
    local element = "ATAD" .. string.pack("<I4I4", 12 + #cipher, #payload) .. cipher
    return "3gmI" .. string.pack("<I4I4I4", 20 + #element, #element, 0) .. "lnrk" .. element
end

function main(binary)
    local folder = path.join(config.builddir({absolute = true}), "tests", "kernelcache")
    os.tryrm(folder)
    os.mkdir(folder)
    local magic = string.pack("<I4", 0xfeedface)
    local plain = magic .. "revenant" .. "revenant"
    local literals = magic .. "revenant"
    local stream = string.char(0xff) .. literals:sub(1, 8) .. string.char(0x0f) .. literals:sub(9, 12) .. string.char(0xf2, 0xf5)
    local image = path.join(folder, "kernelcache.img3")
    io.writefile(image, img3(folder, container(plain, stream)), {encoding = "binary"})
    local output = path.join(folder, "kernelcache")
    os.vrunv(binary, {"kernelcache", image, KEY, IV, output})
    assert(io.readfile(output, {encoding = "binary"}) == plain, "the decoded kernelcache differs from the plain image")
    local wrong = KEY:sub(1, -3) .. "00"
    local decoded = try { function () os.runv(binary, {"kernelcache", image, wrong, IV, path.join(folder, "wrong")}) return true end }
    assert(not decoded, "a wrong key decoded to a kernelcache")
    os.tryrm(folder)
end
