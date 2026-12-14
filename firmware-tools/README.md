# firmware-tools

`revenant-firmware` decrypts the FileVault root filesystem images of iOS 2 to 9 with CommonCrypto, unwraps the wkms
key of iOS 18's Apple Encrypted Archives with CryptoKit's HPKE for the system's `aea` to decrypt, and decodes an IMG3 or IM4P
kernelcache: it decrypts the DATA element or the IM4P payload with AES-CBC and unpacks the complzss container, checked by its Adler-32,
into the kernel's Mach-O file.

    revenant-firmware filevault IMAGE HEXKEY OUTPUT
    revenant-firmware aea-key ARCHIVE
    revenant-firmware kernelcache IMAGE HEXKEY HEXIV OUTPUT

It is a project of its own and depends on nothing else in this repository:

    xmake build -P firmware-tools
    xmake test -P firmware-tools

The package `firmware-tools` builds this folder from a pinned commit of the repository, so the `iphoneos-firmware`
package takes it as a host tool.
