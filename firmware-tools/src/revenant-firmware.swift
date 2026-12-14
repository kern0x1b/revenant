import CommonCrypto
import CryptoKit
import Foundation

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(1)
}

func bytes(hex: String) -> [UInt8] {
    var result: [UInt8] = []
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
        guard let byte = UInt8(hex[index..<next], radix: 16) else { fail("\(hex) is not a hexadecimal key") }
        result.append(byte)
        index = next
    }
    return result
}

func bigEndian<T: FixedWidthInteger>(_ data: Data, at offset: Int, as type: T.Type) -> T {
    data.subdata(in: offset..<offset + MemoryLayout<T>.size).reduce(T(0)) { $0 << 8 | T($1) }
}

func littleEndian<T: FixedWidthInteger>(_ data: Data, at offset: Int, as type: T.Type) -> T {
    data.subdata(in: offset..<offset + MemoryLayout<T>.size).reversed().reduce(T(0)) { $0 << 8 | T($1) }
}

func filevault(input: String, key: String, output: String) {
    let material = bytes(hex: key)
    guard material.count == 36 else { fail("a FileVault image key is 36 bytes (AES-128 and HMAC-SHA1), not \(material.count)") }
    let aesKey = Array(material[0..<16]), hmacKey = Array(material[16..<36])
    guard let source = FileHandle(forReadingAtPath: input) else { fail("cannot read \(input)") }
    let header = source.readData(ofLength: 72)
    guard header.count == 72, header.prefix(8) == Data("encrcdsa".utf8) else { fail("\(input) is not an encrcdsa image") }
    guard bigEndian(header, at: 8, as: UInt32.self) == 2 else { fail("\(input) is an encrcdsa image of a version other than 2") }
    let blockSize = Int(bigEndian(header, at: 52, as: UInt32.self))
    let dataSize = bigEndian(header, at: 56, as: UInt64.self)
    let dataOffset = bigEndian(header, at: 64, as: UInt64.self)
    guard FileManager.default.createFile(atPath: output, contents: nil), let sink = FileHandle(forWritingAtPath: output) else { fail("cannot write \(output)") }
    var cryptor: CCCryptorRef?
    guard CCCryptorCreate(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), 0, aesKey, aesKey.count, nil, &cryptor) == kCCSuccess else { fail("cannot set up AES") }
    defer { CCCryptorRelease(cryptor) }
    try? source.seek(toOffset: dataOffset)
    let batch = 256
    var remaining = dataSize, chunk: UInt32 = 0
    var plain = [UInt8](repeating: 0, count: blockSize)
    var iv = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
    while remaining > 0 {
        let read = source.readData(ofLength: blockSize * batch)
        guard read.count > 0, read.count % blockSize == 0 else { fail("\(input) ends before its declared size") }
        var out = Data(capacity: read.count)
        read.withUnsafeBytes { (cipher: UnsafeRawBufferPointer) in
            for start in stride(from: 0, to: read.count, by: blockSize) where remaining > 0 {
                var number = chunk.bigEndian
                CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA1), hmacKey, hmacKey.count, &number, 4, &iv)
                CCCryptorReset(cryptor, iv)
                var moved = 0
                CCCryptorUpdate(cryptor, cipher.baseAddress! + start, blockSize, &plain, blockSize, &moved)
                let kept = Int(min(UInt64(blockSize), remaining))
                out.append(plain, count: kept)
                remaining -= UInt64(kept)
                chunk += 1
            }
        }
        sink.write(out)
    }
    sink.closeFile()
}

func aeaKey(input: String) {
    guard let source = FileHandle(forReadingAtPath: input) else { fail("cannot read \(input)") }
    let header = source.readData(ofLength: 12)
    guard header.count == 12, header.prefix(4) == Data("AEA1".utf8) else { fail("\(input) is not an Apple Encrypted Archive") }
    let authLength = Int(littleEndian(header, at: 8, as: UInt32.self))
    let auth = source.readData(ofLength: authLength)
    var fields: [String: Data] = [:]
    var offset = 0
    while offset + 4 <= auth.count {
        let length = Int(littleEndian(auth, at: offset, as: UInt32.self))
        guard length >= 4, offset + length <= auth.count else { break }
        let entry = auth.subdata(in: offset + 4..<offset + length)
        if let separator = entry.firstIndex(of: 0) {
            fields[String(decoding: entry[entry.startIndex..<separator], as: UTF8.self)] = entry.subdata(in: separator + 1..<entry.endIndex)
        }
        offset += length
    }
    guard let urlData = fields["com.apple.wkms.fcs-key-url"], let url = URL(string: String(decoding: urlData, as: UTF8.self)),
          let responseData = fields["com.apple.wkms.fcs-response"],
          let response = try? JSONSerialization.jsonObject(with: responseData) as? [String: String],
          let enc = response["enc-request"].flatMap({ Data(base64Encoded: $0) }),
          let wrapped = response["wrapped-key"].flatMap({ Data(base64Encoded: $0) }) else {
        fail("\(input) names no wkms key in its authentication data")
    }
    guard let pem = try? String(contentsOf: url, encoding: .utf8) else { fail("cannot fetch the archive key from \(url)") }
    do {
        let privateKey = try P256.KeyAgreement.PrivateKey(pemRepresentation: pem)
        var recipient = try HPKE.Recipient(privateKey: privateKey, ciphersuite: .P256_SHA256_AES_GCM_256, info: Data(), encapsulatedKey: enc)
        print(try recipient.open(wrapped).base64EncodedString())
    } catch {
        fail("cannot unwrap the key of \(input): \(error)")
    }
}

func img3Payload(_ image: Data) -> (Data, Int) {
    guard image.count >= 20, image.prefix(4) == Data("3gmI".utf8) else { fail("the kernelcache is not an IMG3 container") }
    var at = 20
    while at + 12 <= image.count {
        let tag = image.subdata(in: at..<at + 4)
        let total = Int(littleEndian(image, at: at + 4, as: UInt32.self))
        let size = Int(littleEndian(image, at: at + 8, as: UInt32.self))
        guard total >= 12, at + total <= image.count else { fail("an IMG3 element at offset \(at) claims \(total) bytes, which the file does not hold") }
        if tag == Data("ATAD".utf8) {
            guard size <= total - 12 else { fail("the IMG3 DATA element claims \(size) bytes in a payload of \(total - 12)") }
            return (image.subdata(in: at + 12..<at + total), size)
        }
        at += total
    }
    fail("the IMG3 container holds no DATA element")
}

func derElement(_ data: Data, at offset: Int) -> (tag: UInt8, start: Int, end: Int) {
    guard offset + 2 <= data.count else { fail("a DER element at offset \(offset) runs past the end of the file") }
    let tag = data[offset]
    var length = Int(data[offset + 1])
    var start = offset + 2
    if length & 0x80 != 0 {
        let count = length & 0x7f
        guard count > 0, count <= 4, start + count <= data.count else { fail("the DER element at offset \(offset) has a length of \(count) bytes") }
        length = 0
        for index in 0..<count {
            length = length << 8 | Int(data[start + index])
        }
        start += count
    }
    guard start + length <= data.count else { fail("the DER element at offset \(offset) claims \(length) bytes, which the file does not hold") }
    return (tag, start, start + length)
}

func im4pPayload(_ image: Data) -> Data {
    let outer = derElement(image, at: 0)
    guard outer.tag == 0x30 else { fail("the kernelcache is neither an IMG3 container nor a DER sequence") }
    let magic = derElement(image, at: outer.start)
    guard magic.tag == 0x16, image.subdata(in: magic.start..<magic.end) == Data("IM4P".utf8) else { fail("the kernelcache's DER sequence is not an IM4P payload") }
    let kind = derElement(image, at: magic.end)
    let description = derElement(image, at: kind.end)
    let payload = derElement(image, at: description.end)
    guard payload.tag == 0x04, payload.end <= outer.end else { fail("the IM4P payload holds no octet string after its type and description") }
    return image.subdata(in: payload.start..<payload.end)
}

func aesCBC(_ payload: Data, key: [UInt8], iv: [UInt8]) -> Data {
    guard key.count == 16 || key.count == 32 else { fail("an AES key is 16 or 32 bytes, not \(key.count)") }
    guard iv.count == 16 else { fail("an AES-CBC IV is 16 bytes, not \(iv.count)") }
    guard payload.count % 16 == 0 else { fail("the payload is \(payload.count) bytes, which is not a whole number of AES blocks") }
    var plain = Data(count: payload.count)
    var moved = 0
    let status = plain.withUnsafeMutableBytes { out in
        payload.withUnsafeBytes { input in
            CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), 0, key, key.count, iv,
                    input.baseAddress, payload.count, out.baseAddress, payload.count, &moved)
        }
    }
    guard status == kCCSuccess else { fail("AES-CBC decryption failed with status \(status)") }
    return plain
}

func adler32(_ data: Data) -> UInt32 {
    var a: UInt32 = 1, b: UInt32 = 0
    for byte in data {
        a = (a + UInt32(byte)) % 65521
        b = (b + a) % 65521
    }
    return b << 16 | a
}

func complzss(_ container: Data) -> Data {
    guard container.count >= 0x180, container.prefix(8) == Data("complzss".utf8) else { fail("the decrypted kernelcache is not a complzss container, so the key or IV does not fit it") }
    let checksum = bigEndian(container, at: 8, as: UInt32.self)
    let plainSize = Int(bigEndian(container, at: 12, as: UInt32.self))
    let packedSize = Int(bigEndian(container, at: 16, as: UInt32.self))
    guard bigEndian(container, at: 20, as: UInt32.self) == 1 else { fail("the complzss container is of a version other than 1") }
    let first = 0x180
    guard first + packedSize <= container.count else { fail("the complzss header names \(packedSize) packed bytes after its 384-byte header, and the payload holds \(container.count - first)") }
    let source = [UInt8](container.subdata(in: first..<first + packedSize))
    var window = [UInt8](repeating: 0x20, count: 4096)
    var at = 4096 - 18
    var plain = [UInt8]()
    plain.reserveCapacity(plainSize)
    var position = 0, flags = 0, bits = 0
    func put(_ value: UInt8) {
        plain.append(value)
        window[at] = value
        at = (at + 1) & 4095
    }
    while position < source.count {
        if bits == 0 {
            flags = Int(source[position])
            bits = 8
            position += 1
        }
        let literal = flags & 1 == 1
        flags >>= 1
        bits -= 1
        if literal {
            guard position < source.count else { fail("the complzss stream ends inside a token") }
            put(source[position])
            position += 1
        } else {
            guard position + 1 < source.count else { fail("the complzss stream ends inside a token") }
            let low = Int(source[position]), high = Int(source[position + 1])
            position += 2
            let from = low | (high & 0xF0) << 4
            for step in 0...(high & 0x0F) + 2 {
                put(window[(from + step) & 4095])
            }
        }
    }
    guard plain.count == plainSize else { fail("the complzss stream decodes to \(plain.count) bytes, not the \(plainSize) its header names") }
    let result = Data(plain)
    guard adler32(result) == checksum else { fail("the complzss stream does not match the Adler-32 in its header") }
    return result
}

func kernelcache(input: String, key: String, iv: String, output: String) {
    guard let image = FileManager.default.contents(atPath: input) else { fail("cannot read \(input)") }
    let container: Data
    if image.prefix(4) == Data("3gmI".utf8) {
        let (payload, size) = img3Payload(image)
        container = aesCBC(payload, key: bytes(hex: key), iv: bytes(hex: iv)).prefix(size)
    } else {
        container = aesCBC(im4pPayload(image), key: bytes(hex: key), iv: bytes(hex: iv))
    }
    let kernel = complzss(Data(container))
    let magic = littleEndian(kernel, at: 0, as: UInt32.self)
    guard [0xfeedface, 0xfeedfacf].contains(magic) else { fail("\(input) decodes to bytes that are not a Mach-O file") }
    guard FileManager.default.createFile(atPath: output, contents: kernel) else { fail("cannot write \(output)") }
}

let arguments = CommandLine.arguments
switch (arguments.count > 1 ? arguments[1] : "", arguments.count) {
case ("filevault", 5): filevault(input: arguments[2], key: arguments[3], output: arguments[4])
case ("aea-key", 3): aeaKey(input: arguments[2])
case ("kernelcache", 6): kernelcache(input: arguments[2], key: arguments[3], iv: arguments[4], output: arguments[5])
default: fail("usage: revenant-firmware filevault IMAGE HEXKEY OUTPUT | revenant-firmware aea-key ARCHIVE | revenant-firmware kernelcache IMAGE HEXKEY HEXIV OUTPUT")
}
