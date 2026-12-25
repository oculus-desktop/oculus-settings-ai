plug_files = files(
    'AgentList.vala',
    'AgentsSection.vala',
    'CloudSection.vala',
    'ModelsClient.vala',
    'ProvidersSection.vala',
    'ModelRow.vala',
    'ToolsModel.vala',
    'ToolsSection.vala',
    'ModelsPage.vala',
    'Page.vala',
    'Plug.vala'
)

switchboard_dep = dependency('switchboard-3')
switchboard_plugsdir = switchboard_dep.get_pkgconfig_variable('plugsdir', define_variable: ['libdir', libdir])

plug_deps = [
    dependency('glib-2.0'),
    dependency('gio-2.0'),
    dependency('gobject-2.0'),
    dependency('granite-7'),
    dependency('gtk4', version: '>=4.10'),
    dependency('libadwaita-1', version: '>=1.4'),
    dependency('json-glib-1.0'),
    switchboard_dep
]

shared_module(
    meson.project_name(),
    plug_files,
    config_file,
    dependencies: plug_deps,
    install: true,
    install_dir: join_paths(switchboard_plugsdir, 'system')
)

# Off-screen screenshot of the page, for checking it without the settings app; built only with -Dscreenshot=true
if get_option('screenshot')
    executable(
        'page-shot',
        files('AgentList.vala', 'AgentsSection.vala', 'CloudSection.vala', 'ModelsClient.vala', 'ProvidersSection.vala', 'ModelRow.vala', 'ToolsModel.vala', 'ToolsSection.vala', 'ModelsPage.vala', 'Page.vala', 'PageShot.vala'),
        config_file,
        dependencies: [
            dependency('glib-2.0'), dependency('gio-2.0'), dependency('gobject-2.0'),
            dependency('granite-7'), dependency('gtk4'), dependency('libadwaita-1'),
            dependency('json-glib-1.0'), dependency('gee-0.8'), dependency('graphene-gobject-1.0'), switchboard_dep,
        ]
    )
endif
