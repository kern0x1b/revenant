"""The C and Objective-C toolchain for armv7 iOS 6.

rules_cc's unix_cc_toolchain_config.bzl has no action for objc-compile, so objc_library refuses it. The flags are
the addon's, one list per language, from paths.bzl. The rest is what Bazel adds itself (its legacy features), except
where a legacy feature leaves the Objective-C actions out.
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
load(
    ":paths.bzl",
    "AR",
    "ASM_FLAGS",
    "BUILTIN_INCLUDE_DIRECTORIES",
    "CLANG",
    "CXX_FLAGS",
    "C_FLAGS",
    "INPUTS_DIGEST",
    "LINK_FLAGS",
    "OBJCXX_FLAGS",
    "OBJC_FLAGS",
)
load(":strip.bzl", "STRIP")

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
def _strip_action():
    return action_config(
        action_name = ACTION_NAMES.strip,
        enabled = True,
        tools = [tool(path = STRIP)],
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
    features = [
        feature(
            name = "default_compile_flags",
            enabled = True,
            flag_sets = [
                _flags(_ASSEMBLE, ASM_FLAGS),
                _flags(_C, C_FLAGS),
                _flags(_CXX, CXX_FLAGS),
                _flags(_OBJC, OBJC_FLAGS),
                _flags(_OBJCXX, OBJCXX_FLAGS),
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
        feature(name = "default_link_flags", enabled = True, flag_sets = [_flags(_LINK, LINK_FLAGS)]),
        # Bazel does not track what is read by absolute path. The digest of those inputs that keep their path when
        # their content changes (the lowered overlay, the link stubs, the NEON headers) is part of every action's key.
        feature(
            name = "revenant_inputs",
            enabled = True,
            env_sets = [env_set(
                actions = _COMPILE + _LINK,
                env_entries = [env_entry(key = "REVENANT_INPUTS", value = INPUTS_DIGEST)],
            )],
        ),
    ]

    # Every action names its tool here. With a tool_paths list instead, rules_cc also demands nm and objdump, which
    # this toolchain does not give; and it has no action for the two Objective-C compilations at all.
    action_configs = (
        _actions(_COMPILE, CLANG, _COMPILE_IMPLIES) +
        _actions([ACTION_NAMES.cpp_link_executable], CLANG, _EXECUTABLE_IMPLIES) +
        _actions(
            [ACTION_NAMES.cpp_link_dynamic_library, ACTION_NAMES.cpp_link_nodeps_dynamic_library],
            CLANG,
            _LIBRARY_IMPLIES,
        ) +
        _actions([ACTION_NAMES.cpp_link_static_library], AR, ["archiver_flags", "linker_param_file"]) +
        [_strip_action()]
    )

    return cc_common.create_cc_toolchain_config_info(
        ctx = ctx,
        toolchain_identifier = "revenant-ios-armv7",
        host_system_name = "local",
        target_system_name = "armv7-apple-ios",
        target_cpu = "armv7",
        # Bazel takes its Mach-O forms of the archive and link command lines from this value.
        target_libc = "macosx",
        compiler = "clang",
        abi_version = "local",
        abi_libc_version = "local",
        action_configs = action_configs,
        features = features,
        cxx_builtin_include_directories = BUILTIN_INCLUDE_DIRECTORIES,
    )

cc_toolchain_config = rule(
    implementation = _impl,
    provides = [CcToolchainConfigInfo],
)
