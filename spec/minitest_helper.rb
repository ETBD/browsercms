ENV["RAILS_ENV"] = "test"
require 'simplecov'

require File.expand_path("../../test/dummy/config/environment.rb", __FILE__)
require "rails/test_help"
require "minitest/spec"
# mocha 1.x's adapter references MiniTest::Assertion; delete when mocha is 2.x.
MiniTest = Minitest unless defined?(MiniTest)
require 'mocha/minitest'

Dir["#{File.dirname(__FILE__)}/support/**/*.rb"].each { |f| require f }
require File.expand_path("../../test/factories/factories", __FILE__)
require File.expand_path("../../test/factories/attachable_factories", __FILE__)

require 'minitest/reporters'
Minitest::Reporters.use!

require 'database_cleaner'
DatabaseCleaner.strategy = :truncation

class Minitest::Spec
  after :each do
    DatabaseCleaner.clean
  end
  include FactoryBot::Syntax::Methods
  include FactoryHelpers
end
