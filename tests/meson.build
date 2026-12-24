tools_test = executable(
    'tools-model-test',
    files('ToolsModelTest.vala', meson.project_source_root() / 'src' / 'ToolsModel.vala'),
    config_file,
    dependencies: [dependency('glib-2.0'), dependency('gobject-2.0'), dependency('gio-2.0'), dependency('json-glib-1.0')],
)
test('tools-model', tools_test)
