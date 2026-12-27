project(
    'mangojuice', 'vala',
    version: '1.0.1',
    default_options: [
        'warning_level=0',
        'prefix=/usr',
    ]
)

app_id = 'io.github.radiolamp.mangojuice'
i18n = import('i18n')
gnome = import('gnome')

add_project_arguments(
    '-DGETTEXT_PACKAGE="@0@"'.format(meson.project_name()),
    language: 'c'
)

name_suffix = ''
app_id_suffix = ''
version_suffix = ''

if get_option('is_devel')
  name_suffix = ' (Devel)'
  app_id_suffix = '-Devel'

  find_program('git', required: true)
  vcs_tag = run_command('git', 'rev-parse', '--short', 'HEAD', check: true).stdout().strip()
  version_suffix = '-dev.@0@'.format(vcs_tag)
endif

conf = configuration_data()
conf.set('APP_ID_RELEVANT', app_id)
conf.set10('IS_DEVEL', get_option('is_devel'))
conf.set_quoted('DATADIR', join_paths(get_option('prefix'), get_option('datadir')))
conf.set_quoted('GNOMELOCALEDIR', join_paths(get_option('prefix'), get_option('localedir')))
conf.set_quoted('VERSION', meson.project_version() + version_suffix)

add_project_arguments(
    '-Wno-discarded-qualifiers',
    '-Wno-incompatible-pointer-types',
    language: 'c'
)

subdir('data')
subdir('src')
subdir('po')

config_saver_test = executable(
    'test-config-saver',
    'tests/test_config_saver.vala',
    'src/config.vapi',
    'src/config/paths.vala',
    'src/config/saver.vala',
    include_directories: include_directories('src'),
    dependencies: [
        dependency('gtk4'),
        dependency('gee-0.8')
    ]
)
test('config-saver-debounce', config_saver_test)

shader_sources_test = executable(
    'test-shader-sources',
    'tests/test_shader_sources.vala',
    'src/vkbasalt/shader_sources.vala',
    'src/vkbasalt/shader_extractor.vala',
    dependencies: [
        dependency('gio-2.0'),
        dependency('gee-0.8'),
        dependency('libarchive')
    ]
)
test('shader-sources-nested-paths', shader_sources_test)
