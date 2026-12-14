package("cacert")
    set_homepage("https://curl.se/docs/caextract.html")
    set_description("The CA certificate bundle curl extracts from Mozilla's trust store, cacert-2026-08-13.pem: the trust store the standalone WebKit application verifies TLS against, installed as cacert.pem")
    set_license("MPL-2.0")

    add_urls("https://curl.se/ca/cacert-$(version).pem", {version = function (version)
        return (tostring(version):gsub("%.", "-"))
    end})
    add_versions("2026.08.13", "f66dff1bdf8f96060b8177976f8b7d9254bc89bc4db933d769f7384d28480bc9")

    on_install(function (package)
        os.cp(package:originfile(), package:installdir("cacert.pem"))
    end)
