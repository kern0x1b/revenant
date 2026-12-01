"""The C, C++ and Objective-C toolchain, for armv7 iOS and for the programs the build runs on this machine.

rules_cc's unix_cc_toolchain_config.bzl has no action for objc-compile, so objc_library refuses it. The tools and
the flags, one list per language, are the attributes. The rest is what Bazel adds itself (its legacy features),
except where a legacy feature leaves the Objective-C actions out.
"""

load("@rules_cc//cc:action_names.bzl", "ACTION_NAMES")
load(
    "@rules_cc//cc:cc_toolchain_config_lib.bzl",
    "action_config",
    "env_entry",
    "env_set",
    "feature",
    "flag_group",
    "flag_set",
    "tool",
)
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/toolchains:cc_toolchain_config_info.bzl", "CcToolchainConfigInfo")

_ASSEMBLE = [ACTION_NAMES.assemble, ACTION_NAMES.preprocess_assemble]
_C = [ACTION_NAMES.c_compile, ACTION_NAMES.linkstamp_compile]
_CXX = [
    ACTION_NAMES.cpp_compile,
    ACTION_NAMES.cpp_header_parsing,
    ACTION_NAMES.cpp_module_codegen,
    ACTION_NAMES.cpp_module_compile,
]
_OBJC = [ACTION_NAMES.objc_compile]
_OBJCXX = [ACTION_NAMES.objcpp_compile]
_COMPILE = _ASSEMBLE + _C + _CXX + _OBJC + _OBJCXX
_LINK = [
    ACTION_NAMES.cpp_link_dynamic_library,
    ACTION_NAMES.cpp_link_executable,
    ACTION_NAMES.cpp_link_nodeps_dynamic_library,
    ACTION_NAMES.objc_executable,
]

# What Bazel's own action of each kind implies.
_COMPILE_IMPLIES = [
    "legacy_compile_flags",
    "user_compile_flags",
    "sysroot",
    "unfiltered_compile_flags",
    "compiler_input_flags",
    "compiler_output_flags",
]
_LINK_IMPLIES = [
    "strip_debug_symbols",
    "linkstamps",
    "output_execpath_flags",
    "runtime_library_search_directories",
    "library_search_directories",
    "libraries_to_link",
    "user_link_flags",
    "legacy_link_flags",
    "linker_param_file",
    "fission_support",
    "sysroot",
]
_EXECUTABLE_IMPLIES = _LINK_IMPLIES + ["force_pic_flags"]
_LIBRARY_IMPLIES = _LINK_IMPLIES + ["build_interface_libraries", "dynamic_library_linker_tool", "shared_flag"]

def _actions(names, program, implies):
    return [
        action_config(action_name = name, enabled = True, tools = [tool(path = program)], implies = implies)
        for name in names
    ]

# The command line of Bazel's own strip action, which it writes only for a toolchain with tool_paths.
def _strip_action(program):
    return action_config(
        action_name = ACTION_NAMES.strip,
        enabled = True,
        tools = [tool(path = program)],
        flag_sets = [flag_set(flag_groups = [
            flag_group(flags = ["-S", "-o", "%{output_file}"]),
            flag_group(flags = ["%{stripopts}"], iterate_over = "stripopts"),
            flag_group(flags = ["%{input_file}"]),
        ])],
    )

def _flags(actions, flags):
    return flag_set(actions = actions, flag_groups = [flag_group(flags = flags)] if flags else [])

def _for_each(actions, variable, flags):
    return flag_set(
        actions = actions,
        flag_groups = [flag_group(flags = flags, iterate_over = variable, expand_if_available = variable)],
    )

def _when(actions, variable, flags):
    return flag_set(actions = actions, flag_groups = [flag_group(flags = flags, expand_if_available = variable)])

def _impl(ctx):
    clang = ctx.attr.clang
    features = [
        feature(
            name = "default_compile_flags",
            enabled = True,
            flag_sets = [
                _flags(_ASSEMBLE, ctx.attr.asm_flags),
                _flags(_C, ctx.attr.c_flags),
                _flags(_CXX, ctx.attr.cxx_flags),
                _flags(_OBJC, ctx.attr.objc_flags),
                _flags(_OBJCXX, ctx.attr.objcxx_flags),
            ],
        ),
        feature(name = "opt", flag_sets = [_flags(_COMPILE, ["-O2", "-DNDEBUG"])]),
        feature(name = "dbg", flag_sets = [_flags(_COMPILE, ["-g"])]),
        # Bazel's own features of these two names pass no define and no copt to an Objective-C action.
        feature(
            name = "preprocessor_defines",
            enabled = True,
            flag_sets = [_for_each(_COMPILE, "preprocessor_defines", ["-D%{preprocessor_defines}"])],
        ),
        # objc_library sets one of the two variables, by the list of sources a file is in.
        feature(name = "objc_arc", enabled = True, flag_sets = [_when(_OBJC + _OBJCXX, "objc_arc", ["-fobjc-arc"])]),
        feature(name = "no_objc_arc", enabled = True, flag_sets = [_when(_OBJC + _OBJCXX, "no_objc_arc", ["-fno-objc-arc"])]),
        feature(
            name = "user_compile_flags",
            enabled = True,
            flag_sets = [_for_each(_COMPILE, "user_compile_flags", ["%{user_compile_flags}"])],
        ),
        # The variables of rules_apple's link of an application, under the action Objective-C links have.
        feature(
            name = "objc_executable",
            enabled = True,
            flag_sets = [flag_set(
                actions = [ACTION_NAMES.objc_executable],
                flag_groups = [
                    flag_group(flags = ["-ObjC", "-filelist", "%{filelist}", "-o", "%{linked_binary}"]),
                    flag_group(flags = ["-force_load", "%{force_load_exec_paths}"], iterate_over = "force_load_exec_paths"),
                    flag_group(flags = ["%{dep_linkopts}"], iterate_over = "dep_linkopts"),
                    flag_group(flags = ["-Wl,%{attr_linkopts}"], iterate_over = "attr_linkopts"),
                    flag_group(flags = ["%{user_link_flags}"], iterate_over = "user_link_flags", expand_if_available = "user_link_flags"),
                ],
            )],
        ),
        feature(name = "default_link_flags", enabled = True, flag_sets = [_flags(_LINK, ctx.attr.link_flags)]),
        # Bazel does not track what is read by absolute path. The digest of those inputs that keep their path when
        # their content changes (the lowered overlay, the link stubs, the NEON headers) is part of every action's key.
        feature(
            name = "revenant_inputs",
            enabled = True,
            env_sets = [env_set(
                actions = _COMPILE + _LINK,
                env_entries = [env_entry(key = "REVENANT_INPUTS", value = ctx.attr.inputs_digest)],
            )],
        ),
    ]

    # Every action names its tool here. With a tool_paths list instead, rules_cc also demands nm and objdump, which
    # this toolchain does not give; and it has no action for the two Objective-C compilations at all.
    action_configs = (
        _actions(_COMPILE, clang, _COMPILE_IMPLIES) +
        _actions([ACTION_NAMES.cpp_link_executable], clang, _EXECUTABLE_IMPLIES) +
        _actions(
            [ACTION_NAMES.cpp_link_dynamic_library, ACTION_NAMES.cpp_link_nodeps_dynamic_library],
            clang,
            _LIBRARY_IMPLIES,
        ) +
        _actions([ACTION_NAMES.cpp_link_static_library], ctx.attr.ar, ["archiver_flags", "linker_param_file"]) +
        _actions([ACTION_NAMES.objc_executable], clang, []) +
        [_strip_action(ctx.attr.strip)]
    )

    return cc_common.create_cc_toolchain_config_info(
        ctx = ctx,
        toolchain_identifier = ctx.attr.identifier,
        host_system_name = "local",
        # rules_swift takes the triple of a Swift compilation from this name.
        target_system_name = ctx.attr.system_name,
        target_cpu = ctx.attr.cpu,
        # Bazel takes its Mach-O forms of the archive and link command lines from this value.
        target_libc = "macosx",
        compiler = "clang",
        abi_version = "local",
        abi_libc_version = "local",
        action_configs = action_configs,
        features = features,
        cxx_builtin_include_directories = ctx.attr.builtin_include_directories,
    )

cc_toolchain_config = rule(
    implementation = _impl,
    attrs = {
        "identifier": attr.string(mandatory = True),
        "system_name": attr.string(mandatory = True),
        "cpu": attr.string(mandatory = True),
        "clang": attr.string(mandatory = True),
        "ar": attr.string(mandatory = True),
        "strip": attr.string(mandatory = True),
        "asm_flags": attr.string_list(),
        "c_flags": attr.string_list(),
        "cxx_flags": attr.string_list(),
        "objc_flags": attr.string_list(),
        "objcxx_flags": attr.string_list(),
        "link_flags": attr.string_list(),
        "builtin_include_directories": attr.string_list(mandatory = True),
        "inputs_digest": attr.string(mandatory = True),
    },
    provides = [CcToolchainConfigInfo],
)
