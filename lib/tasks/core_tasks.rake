    # Tasks for working with BrowserCMS that should not be packaged into the Gem
namespace :db do

  # This copy of the core CMS task is necessary because Engines push all existing Rails tasks under app:db:install
  desc 'Creates and populates the initial BrowserCMS database for a new project.'
  task :install => %w{ db:create db:migrate db:seed }

  desc 'Truncates database tables (without dropping like db:reset)'
  task :clean => :environment do
    require 'database_cleaner'
    DatabaseCleaner.clean_with(:truncation)
  end

  desc '[TEST] Creates sample products'
  task :many_products => :environment do
    (1..100).each do |i|
      Dummy::Product.create(name: "Product #{i}")
    end
  end

  namespace :yard do
    desc "Clean up the YARD api docs"
    task :clean do
      FileUtils.rm_rf "doc/api"
    end
  end
end

namespace :coverage do

  # Checked once after the whole chain: SimpleCov's minimum_coverage would fire per suite.
  desc 'Fail if merged coverage fell below the recorded baseline'
  task :check do
    require 'json'
    # The 5.0 bundle's figure (4.2 measures a little higher); one floor gates both.
    threshold = Float(ENV.fetch('COVERAGE_MINIMUM', '83.71'))
    path = 'coverage/.last_run.json'
    abort "#{path} is missing -- did the suite run?" unless File.exist?(path)

    result = JSON.parse(File.read(path)).fetch('result')

    # 'covered_percent' is simplecov < 0.18's key; 'line' is 0.18+.
    actual = result['line'] || result['covered_percent']
    abort "#{path} has no line-coverage key (got #{result.keys.inspect})" if actual.nil?

    # Floors sit at the measured value, no headroom; explain any change in the commit.
    # Measure on a cleared coverage/.resultset.json: stale or cross-bundle entries skew it.
    # .last_run.json can store 0.01 below the printed report, and this gate reads the JSON.
    branch_threshold = Float(ENV.fetch('COVERAGE_MINIMUM_BRANCH', '70.87'))
    branch = result['branch']

    puts format('Coverage %.2f%% (baseline %.2f%%)', actual, threshold)
    puts format('Branch coverage %.2f%% (baseline %.2f%%)', branch, branch_threshold) if branch

    failures = []
    if actual < threshold
      failures << format('Coverage %.2f%% is below the %.2f%% baseline.', actual, threshold)
    end
    if branch && branch < branch_threshold
      failures << format('Branch coverage %.2f%% is below the %.2f%% baseline.', branch, branch_threshold)
    end
    abort failures.join("\n") unless failures.empty?
  end
end

# These are tasks for the core browsercms project, and shouldn't be bundled into the distributable gem
namespace :project do

  # Could be improved somewhat to get rid of unneeded warnings.
  #desc "run tests against sqlite database"
  #task :sqlite3 do
  #  cp(File.join('config', 'database.sqlite3.yml'), File.join('config', 'database.yml'), :verbose => true)
  #  Rake::Task['db:drop'].invoke
  #  Rake::Task['db:create'].invoke
  #  system "rake db:migrate test"
  #end
  #
  ## Could be improved somewhat to get rid of unneeded warnings.
  #desc "run tests against mysql database"
  #task :mysql do
  #  cp(File.join('config', 'database.mysql.yml'), File.join('config', 'database.yml'), :verbose => true)
  #  Rake::Task['db:drop'].invoke
  #  Rake::Task['db:create'].invoke
  #  system "rake db:migrate test"
  #end

  task :ensure_db_exists do
    unless File.exist?("test/dummy/config/database.yml")
      fail("Need to create a database.yml file before running tests. Run:\n $ rake project:setup[database] to create a sample database.yml for the project.")
    end
  end


  desc 'Copy database.yml files for running tests'
  task :setup, :database do |t, args|
    # drivers = %w(jdbcmysql mysql postgres sqlite3)
    # unless drivers.include?(args[:database])
      # fail("'#{args[:database]}' is not an available database. Choose from one of the following #{drivers.inspect}. i.e\n\t$ rake project:setup[mysql]")
    # end
#
    # source = File.join('test/dummy/config', "database.#{args[:database]}.yml")
    # destination = File.join('test/dummy/config', "database.yml")
    # cp(source, destination, :verbose => true)
  end

  namespace :setup do
    task :mysql do
      Rake::Task['project:setup'].invoke('mysql')
    end
  end
end
