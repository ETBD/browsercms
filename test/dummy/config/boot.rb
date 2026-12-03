# Loads the Gemfile from the root of the project itself, rather than a typical rails app.

require 'rubygems'

# Honour BUNDLE_GEMFILE (Gemfile.next); hardcoding it silently ran every suite on 4.2.
default_gemfile = File.expand_path('../../../../Gemfile', __FILE__)
gemfile = ENV['BUNDLE_GEMFILE'] ? File.expand_path(ENV['BUNDLE_GEMFILE']) : default_gemfile

if File.exist?(gemfile)
  ENV['BUNDLE_GEMFILE'] = gemfile
  require 'bundler'
  Bundler.setup
end

$:.unshift File.expand_path('../../../../lib', __FILE__)

require 'cms/extensions/big_decimal'