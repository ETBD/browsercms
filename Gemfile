# Gemfile.next is a symlink to this file; this is the only thing telling the two bundles apart.
def next?
  File.basename(__FILE__) == "Gemfile.next"
end

source 'http://rubygems.org'

ruby '2.7.8'

# Load this project as a gem.
gemspec
# gem 'query_reviewer' # Enable for performance tuning

gem 'puma', '~> 4'
gem 'railties', next? ? '~> 5.0.0' : '~> 4.2'
# Uncomment to confirm that older versions work (for compaitiblity with Spree 2.2.4/bcms_spree)
# gem 'paperclip', '~> 3.4.1'
# For testing behavior in production
group :production do
  gem 'uglifier'
end

group :development do
  gem 'rake'
  # Dual-boot tooling: next_rails --init, bundle_report.
  gem 'next_rails'
  # gem 'debugger'
  # gem 'quiet_assets'
end
group :test, :development do
  # Rails 5.0's test reporter breaks on minitest >= 5.11 (Minitest::Result); revisit past 5.1.
  if next?
    gem 'minitest', '~> 5.10.3'
  else
    gem 'minitest'
  end
  gem 'minitest-reporters'
  gem 'yard'
  gem 'bluecloth'
  gem 'pry'
  # Not auto-required: it patches Array#grep and floods Ruby 2.7 with Object#=~ warnings.
  gem 'awesome_print', require: false
end

group :test do
  gem 'pg'
  # For the @cli features: generated projects run on this bundle, and `rails new` writes a
  # sqlite3 database.yml. 1.3.x because activerecord 4.2 and 5.0 both pin it.
  gem 'sqlite3', '~> 1.3.6'
  gem 'sass-rails'
  gem 'simplecov', '~> 0.22.0', require: false

  gem 'm'

  gem 'single_test'
  # 5.0 moved assert_template/assigns into this gem, which can't resolve on 4.2.
  gem 'rails-controller-testing' if next?
  gem 'factory_bot_rails', '~> 5.2'
  # 1.x, not 2.x: mocha 2 changes any_instance and configuration behaviour across ~100 call sites.
  gem 'mocha', '~> 1.16', require: false

  # Cucumber and dependencies
  gem 'capybara'
  gem 'cucumber-rails', require: false
  gem 'database_cleaner'
  gem 'launchy'

  # ruby-prof needs this config for installation on modern macos
  # bundle config --global build.ruby-prof --with-cflags="-Wno-incompatible-pointer-types"
  gem 'ruby-prof'
  gem 'aruba', '= 0.14.14'
  gem 'loofah', '= 2.19.1'
  gem 'delayed_job'
end
