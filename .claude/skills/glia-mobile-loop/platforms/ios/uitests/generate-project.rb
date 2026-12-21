#!/usr/bin/env ruby
# Regenerates HarnessUITests.xcodeproj (checked in) from the sources in HarnessUITests/.
# Needs the `xcodeproj` gem only when regenerating; building needs plain xcodebuild.
#
#   ruby platforms/ios/uitests/generate-project.rb
#
# One target: a UI test bundle with no target application. Tests drive GliaTestApp by bundle
# id (XCUIApplication(bundleIdentifier:)), so no host app is built or installed besides the
# XCTest runner that xcodebuild generates. UUIDs are made predictable so regenerating gives
# the same file.
require 'fileutils'
require 'xcodeproj'

dir = __dir__
path = File.join(dir, 'HarnessUITests.xcodeproj')
FileUtils.rm_rf(path)

project = Xcodeproj::Project.new(path)
target = project.new_target(:ui_test_bundle, 'HarnessUITests', :ios, '17.0')

group = project.main_group.new_group('HarnessUITests', 'HarnessUITests')
sources = Dir[File.join(dir, 'HarnessUITests', '*.swift')].sort.map { |f| group.new_file(File.basename(f)) }
target.add_file_references(sources)

target.build_configurations.each do |config|
  s = config.build_settings
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.glia.harness.HarnessUITests'
  s['GENERATE_INFOPLIST_FILE'] = 'YES'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['SUPPORTED_PLATFORMS'] = 'iphonesimulator'
  s['CODE_SIGN_STYLE'] = 'Manual'
  s['CODE_SIGN_IDENTITY'] = '-'
  s['DEVELOPMENT_TEAM'] = ''
  s['COMPILER_INDEX_STORE_ENABLE'] = 'NO'
  s['ENABLE_USER_SCRIPT_SANDBOXING'] = 'YES'
end
project.build_configurations.each do |config|
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  config.build_settings['SDKROOT'] = 'iphoneos'
end

project.predictabilize_uuids
project.save

scheme = Xcodeproj::XCScheme.new
scheme.add_test_target(target)
scheme.test_action.build_configuration = 'Debug'
# No automatic screenshots / screen recordings in the result bundle: the runner takes its own.
scheme.test_action.xml_element.attributes['systemAttachmentLifetime'] = 'keepNever'
scheme.save_as(path, 'HarnessUITests', true)
puts "generated #{path}"
