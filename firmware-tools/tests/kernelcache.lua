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
    local header = "complzss" .. string.pack(">I4I4I4I4", adler32(plain), #plain, #stream, 1)
    return header .. string.rep("\0", 0x180 - #header) .. stream
end

local function der(tag, body)
    local length = #body
    if length < 0x80 then
        return string.char(tag, length) .. body
    end
    local bytes = string.pack(">I4", length):gsub("^%z+", "")
    return string.char(tag, 0x80 | #bytes) .. bytes .. body
end

local function encrypt(folder, payload)
    local padded = payload .. string.rep("\0", (16 - #payload % 16) % 16)
    local plainfile = path.join(folder, "payload.bin")
    local cipherfile = path.join(folder, "payload.enc")
    io.writefile(plainfile, padded, {encoding = "binary"})
    os.vrunv("openssl", {"enc", "-aes-256-cbc", "-nopad", "-K", KEY, "-iv", IV, "-in", plainfile, "-out", cipherfile})
    return io.readfile(cipherfile, {encoding = "binary"})
end

local function im4p(folder, payload)
    return der(0x30, der(0x16, "IM4P") .. der(0x16, "krnl") .. der(0x16, "KernelCacheBuilder") .. der(0x04, encrypt(folder, payload)))
end

local function img3(folder, payload)
    local cipher = encrypt(folder, payload)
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
    local packed = path.join(folder, "kernelcache.im4p")
    io.writefile(packed, im4p(folder, container(plain, stream)), {encoding = "binary"})
    local unpacked = path.join(folder, "kernelcache-im4p")
    os.vrunv(binary, {"kernelcache", packed, KEY, IV, unpacked})
    assert(io.readfile(unpacked, {encoding = "binary"}) == plain, "the kernelcache decoded from IM4P differs from the plain image")
    local wrong = KEY:sub(1, -3) .. "00"
    local decoded = try { function () os.runv(binary, {"kernelcache", image, wrong, IV, path.join(folder, "wrong")}) return true end }
    assert(not decoded, "a wrong key decoded to a kernelcache")
    os.tryrm(folder)
end
