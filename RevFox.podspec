Pod::Spec.new do |s|
  s.name             = 'RevFox'
  s.version          = '0.1.0'
  s.summary          = 'Open-source in-app purchase and subscription infrastructure for iOS.'

  s.description      = <<-DESC
                       RevFox wraps StoreKit 2, reports transactions to a RevFox
                       backend you run yourself, and tells you what each customer is
                       entitled to. Headless: it ships no paywall UI, only the data
                       to build one.
                       DESC

  s.homepage         = 'https://github.com/revfox-dev/revfox-ios'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { 'The RevFox Authors' => 'tanyildiziresul@gmail.com' }
  s.source           = { :git => 'https://github.com/revfox-dev/revfox-ios.git', :tag => s.version.to_s }

  s.ios.deployment_target = '15.0'
  s.swift_version = '6.0'

  s.frameworks = 'StoreKit', 'Security', 'CryptoKit', 'OSLog', 'AdServices'

  s.source_files = 'Sources/RevFox/**/*.swift'
  s.resource_bundles = { 'RevFox' => ['Sources/RevFox/PrivacyInfo.xcprivacy'] }
end
