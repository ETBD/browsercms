ENV["RAILS_ENV"] = "test"
require 'simplecov'

require File.expand_path("../dummy/config/environment.rb", __FILE__)
require "rails/test_help"

Rails.backtrace_cleaner.remove_silencers!

# Load support files
Dir["#{File.dirname(__FILE__)}/support/**/*.rb"].each { |f| require f }

# mocha 1.x's adapter references MiniTest::Assertion; delete when mocha is 2.x.
MiniTest = Minitest unless defined?(MiniTest)
require 'mocha/minitest'
require 'action_view/test_case'

# Allows Generators to be unit tested
require "rails/generators/test_case"

require 'mock_file'
require 'support/factory_helpers'
require 'support/database_helpers'

# I'm not sure why ANY of these FactoryBot requires are necessary at all.
require 'factory_bot'
require 'factories/factories'
require 'factories/attachable_factories'

# No blanket $VERBOSE = nil: deprecation warnings are the upgrade roadmap (see test/quiet_warnings.rb).

require 'support/engine_controller_hacks'

# Start from an empty database: specs truncate mid-run (removing seeded data), so transactional
# tests would otherwise depend on test order.
require 'database_cleaner'
DatabaseCleaner.clean_with(:truncation)

class ActiveSupport::TestCase

  include FactoryBot::Syntax::Methods
  include FactoryHelpers

  # Add more helper methods to be used by all tests here...
  require File.dirname(__FILE__) + '/test_logging'
  include TestLogging
  require File.dirname(__FILE__) + '/custom_assertions'
  include CustomAssertions

  #----- Test Macros -----------------------------------------------------------
  class << self
    def should_validate_presence_of(options)
      factory_name = options.keys.first
      fields = options[factory_name]
      fields.each do |f|
        define_method("test_validates_presence_of_#{f}") do
          model = FactoryBot.build(factory_name, f => nil)
          assert !model.valid?
          assert_has_error_on model, f, "can't be blank"
        end
      end
    end

    def should_validate_uniqueness_of(options)
      class_name = options.keys.first
      fields = options[class_name]
      fields.each do |f|
        define_method("test_validates_uniqueness_of_#{f}") do
          existing_model = FactoryBot.create(class_name)
          model = FactoryBot.build(class_name, f => existing_model.send(f))
          assert !model.valid?
          assert_has_error_on model, f, "has already been taken"
        end
      end
    end
  end


   # Read the actual file contents and return them as a string.
  def file_contents(path_to_file)
    open(path_to_file) {|f| f.read }
  end

  def self.subclasses_from_module(module_name)
    subclasses = []
    mod = module_name.constantize
    if mod.class == Module
      mod.constants.each do |module_const_name|
        begin
          klass_name = "#{module_name}::#{module_const_name}"
          klass = klass_name.constantize
          if klass.class == Class
            subclasses << klass
            subclasses += klass.send(:descendants).collect { |x| x.respond_to?(:constantize) ? x.constantize : x }
          else
            subclasses += subclasses_from_module(klass_name)
          end
        rescue NameError
          raise $!
          puts $!.inspect
        end
      end
    end
    return subclasses
  end

  #----- Fixture/Data related helpers ------------------------------------------

  def admin_user
    cms_users(:user_1)
  end

  def login_as(user)
    sign_in user
    #@request.session[:user_id] = user ? user.id : nil
  end

  def login_as_cms_admin
    given_there_is_a_cmsadmin if Cms::User.count == 0
    admin = Cms::User.first
    login_as(admin)
    admin
  end


  # Takes a list of the names of instance variables to "reset"
  # Each instance variable will be set to a new instance
  # That is found by looking that object by id
  def reset(*args)
    args.each do |v|
      val = instance_variable_get("@#{v}")
      instance_variable_set("@#{v}", val.class.find(val.id))
    end
  end

  # @3.4.x-merge Remove me once Cucumber coverage is added

  # Fixtures add incorrect Section/Section node data. We don't want to replace fixtures AGAIN (this is handled in CMS 3.3)
  # so we can just clean it out using this method where needed to avoid test breakage.
  def remove_all_sitemap_fixtures_to_avoid_bugs
    #Section.delete_all
    #SectionNode.delete_all
    #Page.delete_all
  end

  # @3.4.x-merge Remove me once Cucumber coverage is added

  # Create a 'faux' sitemap which will work for tests (avoids need for fixtures)
  def given_a_site_exists
    Cms::Page.delete_all
    @root = root_section
    @homepage = create(:public_page, :name => "Home", :section => @root, :path => "/")
    @system_section = create(:public_section, :name => "System", :parent => @root, :path => "/system")
    @not_found_page = create(:public_page, :name => "Not Found", :section => @system_section, :path => Cms::ErrorPages::NOT_FOUND_PATH)
    @access_denied_page = create(:public_page, :name => "Access Denied", :section => @system_section, :path => Cms::ErrorPages::FORBIDDEN_PATH)
    @error_page = create(:public_page, :name => "Server Error", :section => @system_section, :path => Cms::ErrorPages::SERVER_ERROR_PATH)
  end
end

ActionDispatch::IntegrationTest.fixture_path = ActiveSupport::TestCase.fixture_path

module Cms::ControllerTestHelper
  def self.included(test_case)
    test_case.send(:include, Cms::PathHelper)
  end

  def request
    @request
  end

  def streaming_file_contents
    #The body of a streaming response is a proc
    streamer = @response.body

    #Create a dummy object for the proc to write to
    output = Object.new

    def output.write(contents)
      (@contents ||= "") << contents
    end

    #run the proc
    streamer.call(@response, output)

    #return what it wrote to the dummy object
    output.instance_variable_get("@contents")
  end
end

class ActionController::TestCase
  include Devise::Test::ControllerHelpers
end

# Unused, and can't pass (login_as asserts 403 after a successful login). Not covered by
# KeywordControllerArgs: integration tests have a different process signature.
module Cms::IntegrationTestHelper
  def login_as(user, password = "password")
    get login_url
    assert_response :success
    post login_url, params: {:login => user.login, :password => password}
    assert_response 403
    assert_equal "", @response.body, "Checking post login"
    assert flash[:notice]
  end

  def login_as_cms_admin
    login_as(Cms::User.first, "cmsadmin")
  end
end

def create_testing_table(name)
  ActiveRecord::Base.connection.instance_eval do
    drop_table(name) if table_exists?(name)
    create_table(name)
  end
end

# Monkey patch to fix ThreadError: already initialized in Rails 4.2 and Ruby 2.6
# https://github.com/rails/rails/issues/34790
if Gem::Version.new(RUBY_VERSION)>=Gem::Version.new('2.6.0')
  if Gem::Version.new(Rails.version) < Gem::Version.new('5.0.0')
    puts 'Patching ActionController::TestResponse to avoid MonitorMixin double-initialize error'
    class ActionController::TestResponse < ActionDispatch::TestResponse
      def recycle!
        # hack to avoid MonitorMixin double-initialize error:
        if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new('2.7.0')
          @mon_data = nil
          @mon_data_owner_object_id = nil
        else
          @mon_mutex = nil
          @mon_mutex_owner_object_id = nil
        end
        initialize
      end
    end
  else
    puts "Monkeypatch for ActionController::TestResponse no longer needed"
  end
end

# Rails 4.2 controller tests take positional params, so `get :x, params: {...}` silently nests them.
# Call sites use the 5.x form; this translates back on 4.2 only. Delete with 4.2 support.
if Gem::Version.new(Rails.version) < Gem::Version.new('5.0.0')
  module KeywordControllerArgs
    TRANSLATABLE = [:params, :session, :flash].freeze

    # Raise rather than drop: a dropped keyword is a test passing for the wrong reason.
    UNTRANSLATABLE = [:xhr, :as, :format, :body, :env, :headers].freeze

    def process(action, http_method = 'GET', *args)
      kwargs = args.first
      keyword_form = args.length == 1 && kwargs.is_a?(Hash) && kwargs.any? &&
        kwargs.keys.all? { |k| TRANSLATABLE.include?(k) || UNTRANSLATABLE.include?(k) }
      return super unless keyword_form

      unsupported = kwargs.keys & UNTRANSLATABLE
      unless unsupported.empty?
        raise ArgumentError, "Rails 4.2 cannot express #{unsupported.inspect} in a " \
                             "controller test. Rewrite the call, or extend the shim " \
                             "in test/test_helper.rb -- do not drop the keyword."
      end

      super(action, http_method, kwargs[:params], kwargs[:session], kwargs[:flash])
    end
  end

  ActionController::TestCase.prepend(KeywordControllerArgs)
  puts 'Translating keyword controller-test args back to Rails 4.2 positional form'
end

# Disable url encoding for Paperclip, it erroneously encodes the '?'
# between the path and the query string.
Paperclip::Attachment.default_options[:escape_url] = false
Paperclip::Attachment.default_options[:validate_media_type] = false
