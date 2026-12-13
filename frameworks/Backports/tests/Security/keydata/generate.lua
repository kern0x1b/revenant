-- Makes the key fixtures of main.c at run time with openssl, so that no private key is kept in the repository.
-- The header keeps the array names main.c reads: P-256 keys in the SecKey external form (04 || X || Y for a public key,
-- 04 || X || Y || K for a private one), PKCS#1 RSA keys, and the signatures over `message` that openssl makes with them.

local MESSAGE = "revenant keydata fixture\n"

-- Hex text (as openssl prints it, with colons and spaces) to a binary string.
local function from_hex(text)
    local digits = text:gsub("[%s:]", "")
    return (digits:gsub("%x%x", function (pair)
        return string.char(tonumber(pair, 16))
    end))
end

-- Reads the public point and the private scalar of a P-256 key from `openssl ec -text`.
local function ec_key(folder, name)
    local pem = path.join(folder, name .. ".pem")
    os.vrunv("openssl", {"ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", pem})
    local text = os.iorunv("openssl", {"ec", "-in", pem, "-text", "-noout"})
    local section, blocks = nil, {priv = "", pub = ""}
    for line in text:gmatch("[^\n]+") do
        if line:match("^priv:") then
            section = "priv"
        elseif line:match("^pub:") then
            section = "pub"
        elseif line:match("^%S") then
            section = nil
        elseif section then
            blocks[section] = blocks[section] .. line
        end
    end
    local point = from_hex(blocks.pub)
    local scalar = from_hex(blocks.priv)
    assert(#point == 65 and point:byte(1) == 4, "openssl made no uncompressed P-256 point for " .. name)
    -- A scalar with a leading zero byte is printed one byte longer; the field is 32 bytes.
    scalar = string.rep("\0", 32 - #scalar) .. scalar:sub(-32)
    return point, point .. scalar
end

local function array(name, data, lines)
    local values = {}
    for index = 1, #data do
        values[index] = string.format("0x%02x", data:byte(index))
    end
    local rows = {}
    for index = 1, #values, 12 do
        table.insert(rows, "  " .. table.concat(values, ", ", index, math.min(index + 11, #values)))
    end
    table.insert(lines, "static const unsigned char " .. name .. "[] = {")
    table.insert(lines, table.concat(rows, ",\n"))
    table.insert(lines, "};")
    table.insert(lines, "static const unsigned int " .. name .. "_length = " .. #data .. ";")
end

-- Writes fixtures.h into `folder` and returns its path. main.c is compiled with -I `folder`.
function write(folder)
    local message = path.join(folder, "message.bin")
    io.writefile(message, MESSAGE, {encoding = "binary"})

    local ec_public, ec_private = ec_key(folder, "ec")
    local ec_other_public, ec_other_private = ec_key(folder, "ec-other")
    local ec_signature = path.join(folder, "ec-signature.der")
    os.vrunv("openssl", {"dgst", "-sha256", "-sign", path.join(folder, "ec.pem"), "-out", ec_signature, message})

    local rsa = path.join(folder, "rsa.pem")
    local rsa_other = path.join(folder, "rsa-other.pem")
    os.vrunv("openssl", {"genrsa", "-out", rsa, "2048"})
    os.vrunv("openssl", {"genrsa", "-out", rsa_other, "2048"})
    local rsa_private = path.join(folder, "rsa-private.der")
    local rsa_public = path.join(folder, "rsa-public.der")
    local rsa_other_public = path.join(folder, "rsa-other-public.der")
    local rsa_signature = path.join(folder, "rsa-signature.bin")
    os.vrunv("openssl", {"rsa", "-in", rsa, "-outform", "DER", "-out", rsa_private})
    os.vrunv("openssl", {"rsa", "-in", rsa, "-RSAPublicKey_out", "-outform", "DER", "-out", rsa_public})
    os.vrunv("openssl", {"rsa", "-in", rsa_other, "-RSAPublicKey_out", "-outform", "DER", "-out", rsa_other_public})
    os.vrunv("openssl", {"dgst", "-sha256", "-sign", rsa, "-out", rsa_signature, message})

    local data = {
        message = MESSAGE,
        ec_public = ec_public,
        ec_private = ec_private,
        ec_other_public = ec_other_public,
        ec_other_private = ec_other_private,
        ec_signature = io.readfile(ec_signature, {encoding = "binary"}),
        rsa_private = io.readfile(rsa_private, {encoding = "binary"}),
        rsa_public = io.readfile(rsa_public, {encoding = "binary"}),
        rsa_other_public = io.readfile(rsa_other_public, {encoding = "binary"}),
        rsa_signature = io.readfile(rsa_signature, {encoding = "binary"}),
    }
    local names = {"message", "ec_public", "ec_private", "ec_other_public", "ec_other_private", "ec_signature",
                   "rsa_private", "rsa_public", "rsa_other_public", "rsa_signature"}
    local lines = {"#pragma once", "/* Made at run time by generate.lua with openssl. */"}
    for _, name in ipairs(names) do
        array(name, data[name], lines)
    end
    local header = path.join(folder, "fixtures.h")
    io.writefile(header, table.concat(lines, "\n") .. "\n")
    return header
end
