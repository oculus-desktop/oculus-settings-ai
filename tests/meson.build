tools_test = executable(
    'tools-model-test',
    files('ToolsModelTest.vala', meson.project_source_root() / 'src' / 'ToolsModel.vala'),
    config_file,
    dependencies: [dependency('glib-2.0'), dependency('gobject-2.0'), dependency('gio-2.0'), dependency('json-glib-1.0')],
)
test('tools-model', tools_test)

agent_list_test = executable(
    'agent-list-test',
    files('AgentListTest.vala', meson.project_source_root() / 'src' / 'AgentList.vala'),
    dependencies: [dependency('glib-2.0'), dependency('gobject-2.0')],
)
test('agent-list', agent_list_test)

# The whole page against a fake model service, on D-Bus and on its socket, and a fake oculus-agent
test_schemas = custom_target(
    'gschemas.compiled',
    output: 'gschemas.compiled',
    command: [find_program('glib-compile-schemas'), '--targetdir=@OUTDIR@', meson.current_source_dir()],
    build_by_default: false,
)

page_test = executable(
    'page-test',
    'PageTest.vala',
    'FakeServices.vala',
    plug_files,
    config_file,
    dependencies: plug_deps,
    build_by_default: false,
    install: false,
)

foreach area : ['general', 'agent-defaults', 'models', 'providers', 'tools']
    test(area, page_test,
        args: [area],
        depends: test_schemas,
        env: [
            'GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
            'GSETTINGS_BACKEND=memory',
        ],
    )
endforeach
