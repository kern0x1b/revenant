"""The validation of an application's imports: the images of its bundle, as it is installed."""

load("@rules_apple//apple:providers.bzl", "AppleBundleInfo")
load("//check:imports.bzl", "CHECK_ATTRS", "check_imports")

def _bundled_imports_impl(target, ctx):
    # An extension or a framework loads what its application carries, and is checked inside the application.
    if AppleBundleInfo not in target or target[AppleBundleInfo].bundle_extension != ".app":
        return []
    archive = target[AppleBundleInfo].archive
    return check_imports(ctx, target, depset([archive]), ["--bundle", archive])

bundled_imports = aspect(
    implementation = _bundled_imports_impl,
    attrs = CHECK_ATTRS,
)
