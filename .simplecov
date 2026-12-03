# Loaded by every suite's entry point (via simplecov); see test/quiet_warnings.rb.
require_relative 'test/quiet_warnings'

SimpleCov.start 'rails' do
  # A full run outlasts the 600s default, and earlier suites would silently drop out of the merge.
  merge_timeout 3600

  enable_coverage :branch

  # Each suite names itself (set by the Rakefile), or two can overwrite each other in the resultset.
  command_name ENV['COVERAGE_SUITE'] if ENV['COVERAGE_SUITE']

  # Generator templates are copied into apps, not run here (loading demo.seeds.rb would execute it).
  add_filter { |src| src.filename.include?("/lib/generators/") && src.filename.include?("/templates/") }
  add_filter { |src| src.filename.include?("/lib/templates/") }
end
