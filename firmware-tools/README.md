# firmware-tools

`revenant-firmware` decrypts the FileVault root filesystem images of iOS 2 to 9 with CommonCrypto, and unwraps the wkms
key of iOS 18's Apple Encrypted Archives with CryptoKit's HPKE for the system's `aea` to decrypt.

It is a project of its own and depends on nothing else in this repository:

    cd firmware-tools
    xmake

The package `firmware-tools` builds this folder from a pinned commit of the repository, so the firmware packages take it
as a host tool.
