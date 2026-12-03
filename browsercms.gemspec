require File.dirname(__FILE__) + "/lib/cms/version.rb"

# Dual-boot: Bundler sets BUNDLE_GEMFILE to .../Gemfile.next for the next bundle (the Gemfile's
# next? isn't in scope here). Defaults to 4.2, so a plain `gem build` is unchanged. Replace with
# a version range once Rails 5.0 is supported.
NEXT_BOOT = ENV["BUNDLE_GEMFILE"].to_s.end_with?("Gemfile.next")

Gem::Specification.new do |s|
  s.platform = Gem::Platform::RUBY
  s.name = "browsercms"
  s.version = Cms::VERSION

  s.authors = ["BrowserMedia"]
  s.homepage = "http://www.browsercms.org"
  s.summary = %q{Web Content Management in Rails}
  s.description = %q{BrowserCMS is a general purpose, open source Web Content Management System (CMS) that supports Ruby on Rails v4.0. It can be used as a standalone CMS, added to existing Rails projects or extended using Rails Engines.}
  s.email = %q{github@browsermedia.com}
  s.extra_rdoc_files = %w{
      LICENSE.txt
      COPYRIGHT.txt
      GPL.txt
      README.markdown
  }
  s.required_ruby_version = '>= 2.3.0'

  s.files = Dir["{app,bin,db,doc,lib,vendor}/**/*"]
  s.files += Dir[".yardopts"]
  s.files += Dir["config/routes.rb"]
  s.files -= Dir["lib/tasks/**/*"]
  s.files += Dir["lib/tasks/cms.rake"]

  # Test files are not used and throwing 'Gem::Package::TooLongFileName' errors during packaging, so we are going to skip for now.
  #s.test_files = Dir["test/**/*"]
  #s.files -= Dir["test/dummy/*"]

  s.executables = ["bcms", "browsercms"]

  s.add_dependency("rails", NEXT_BOOT ? "~> 5.0.0" : "~> 4.2.0")
  s.add_dependency("devise", "~> 4.0")
  s.add_dependency("sass-rails")
  s.add_dependency("bootstrap-sass")
  s.add_dependency("compass-rails")
  s.add_dependency("ancestry", "~> 3.0.0")
  # 4.3 has no Rails 5 Railtie, so the CMS layout can't load ckeditor on 5.0. 4.5.10 is the first
  # that loads. It is also an editor upgrade, and no @javascript test would catch a regression.
  s.add_dependency("ckeditor_rails", NEXT_BOOT ? "~> 4.5.10" : "~> 4.3.0")
  s.add_dependency("underscore-rails", "~> 1.4")
  # jquery-rails 3.x caps railties < 5.0.
  s.add_dependency("jquery-rails", NEXT_BOOT ? "~> 4.0" : "~> 3.1")
  s.add_dependency("jquery-ui-rails", "~> 4.1")
  s.add_dependency("paperclip", "~> 5.0")
  s.add_dependency("panoramic")
  s.add_dependency("will_paginate", "3.3.1")
  s.add_dependency("actionpack-page_caching", "~>1.0")
  # simple_form 3.1 caps actionpack/activemodel ~> 4.0.
  s.add_dependency("simple_form", NEXT_BOOT ? "~> 3.5" : "~> 3.1.0")
  # Used directly (respond_with, class-level respond_to), not just via devise. Unconstrained:
  # the 4.2 bundle resolves 2.x, and 3.x requires Rails 5.
  s.add_dependency("responders")
  s.add_dependency("bigdecimal")
  # Required only for bcms-upgrade
  s.add_dependency "term-ansicolor"
end
