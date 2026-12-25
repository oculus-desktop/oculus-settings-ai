# The icons of the Models, Cloud Providers and Tools pages, each drawn per size
foreach page : ['models', 'providers', 'tools']
    foreach size : ['16', '24', '32', '48', '64', '128']
        foreach scale : ['', '@2']
            install_data(
                join_paths('icons', page, size + '.svg'),
                install_dir: get_option('datadir') / 'icons' / 'hicolor' / '@0@x@0@@1@'.format(size, scale) / 'apps',
                rename: 'com.oculusdesktop.settings.ai.@0@.svg'.format(page)
            )
        endforeach
    endforeach
endforeach
