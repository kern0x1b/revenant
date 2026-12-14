-- The copy of a PNG file into a bundle, in the place of Xcode's pngcrush, which rules_apple runs where it would compress
-- the file.
--
-- `xmake lua copy_png.lua INPUT OUTPUT`, as the PNG action of a build runs it. iOS 6 reads a plain PNG file as it is, so
-- the file is copied unchanged. A file which is no PNG file is refused, and nothing is written for it.

local SIGNATURE = "\137PNG\r\n\26\n"

function main(input, output)
    if not input or not output then
        raise("copy_png takes an input and an output file")
    end
    local file = io.open(input, "rb")
    if not file then
        raise("%s cannot be read", input)
    end
    local head = file:read(#SIGNATURE)
    file:close()
    if head ~= SIGNATURE then
        raise("%s is not a PNG file", input)
    end
    os.cp(input, output)
end
