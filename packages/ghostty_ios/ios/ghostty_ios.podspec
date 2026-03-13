Pod::Spec.new do |s|
  s.name             = 'ghostty_ios'
  s.version          = '0.1.0'
  s.summary          = 'iOS Ghostty terminal plugin (FFI)'
  s.homepage         = 'https://github.com/user/terminal_hime'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Author' => 'author@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.platform         = :ios, '16.0'
  s.swift_version    = '5.0'

  # Link pre-built libghostty static library
  # Uncomment when native library is built:
  # s.vendored_libraries = 'Frameworks/libghostty.a'
  # s.preserve_paths     = 'Frameworks/**'
  # s.pod_target_xcconfig = {
  #   'DEFINES_MODULE' => 'YES',
  #   'HEADER_SEARCH_PATHS' => '"$(PODS_TARGET_SRCROOT)/Frameworks/include"',
  #   'OTHER_LDFLAGS' => '-lghostty',
  # }

  s.dependency 'Flutter'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
end
