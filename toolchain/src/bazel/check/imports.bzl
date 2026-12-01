"""The validation action of a link: every non-weak import of what was linked resolves on the phone's iOS.

The rc file names the aspect, so it is applied to the targets a command builds. An application is checked as its
bundle, by apple/imports.bzl; here is a linked image by itself.
"""

load(":paths.bzl", "BACKPORTS", "CACHE", "LIBRARY_FOLDERS", "XMAKE")

# The rules whose output is an image the linker made.
_LINKED = [
    "cc_binary",
    "cc_shared_library",
    "cc_test",
    "swift_binary",
    "swift_test",
]

CHECK_ATTRS = {
    "_script": attr.label(
        allow_single_file = True,
        default = Label("//check:tools/apple/check_imports.lua"),
    ),
    "_tools": attr.label(default = Label("//check:tools")),
}

def check_imports(ctx, target, inputs, arguments):
    """Declares the check of `inputs` as a validation of `target`.

    Args:
        ctx: the aspect's context, which carries CHECK_ATTRS.
        target: the checked target.
        inputs: the files the check reads.
        arguments: the options of check_imports.lua which name them.

    Returns:
        The providers of the aspect.
    """
    output = ctx.actions.declare_file(target.label.name + ".imports")
    args = ctx.actions.args()
    args.add("lua")
    args.add(ctx.file._script)
    args.add("--output", output)
    args.add("--cache", CACHE)
    args.add("--backports", BACKPORTS)
    args.add_all(LIBRARY_FOLDERS, before_each = "--libraries")
    args.add_all(arguments)
    ctx.actions.run(
        executable = XMAKE,
        arguments = [args],
        inputs = depset(ctx.files._tools, transitive = [inputs]),
        outputs = [output],
        # The action writes beside its output alone, and xmake would save a history beside a project it finds.
        env = {"XMAKE_COLORTERM": "nocolor", "XMAKE_SKIP_HISTORY": "y"},
        mnemonic = "CheckImports",
        progress_message = "Checking the imports of %{label}",
    )
    return [OutputGroupInfo(_validation = depset([output]))]

def _linked_imports_impl(target, ctx):
    if ctx.rule.kind not in _LINKED:
        return []
    binary = target[DefaultInfo].files_to_run.executable
    if not binary:
        binary = [file for file in target[DefaultInfo].files.to_list() if file.extension == "dylib"][0]
    libraries = [
        file
        for file in target[DefaultInfo].default_runfiles.files.to_list()
        if file.extension == "dylib" and file != binary
    ]
    arguments = ["--binary", binary]
    for library in libraries:
        arguments.extend(["--library", library])
    return check_imports(ctx, target, depset([binary] + libraries), arguments)

linked_imports = aspect(
    implementation = _linked_imports_impl,
    attrs = CHECK_ATTRS,
)
