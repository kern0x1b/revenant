-- Makes the TLS test identity at run time with openssl, so that no private key is kept in the repository.
local PASSPHRASE = "revenant"

-- Writes identity.p12 into `folder` (a PKCS#12 file that SecPKCS12Import reads with the passphrase) and returns its path.
function write(folder)
    local key = path.join(folder, "identity-key.pem")
    local certificate = path.join(folder, "identity-cert.pem")
    local identity = path.join(folder, "identity.p12")
    os.vrunv("openssl", {"req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "3650", "-subj", "/CN=127.0.0.1",
                         "-keyout", key, "-out", certificate})
    os.vrunv("openssl", {"pkcs12", "-export", "-inkey", key, "-in", certificate, "-out", identity, "-passout", "pass:" .. PASSPHRASE})
    return identity
end
