require 'test_helper'

# Checks Zeitwerk's naming contract (the path implies the constant) now, so Rails 6.0 doesn't
# find every violation at boot. The test env has eager_load = false, so this asks explicitly.
class EagerLoadTest < ActiveSupport::TestCase

  # Every entry is a Rails 6.0 boot failure. Don't add to this list to make the test pass.
  KNOWN_ZEITWERK_MISMATCHES = {
    # Defines a bare ListPortletHelper; it works today via helper lookup, not autoloading.
    'Helpers::Cms::ListPortletHelper' => 'app/portlets/helpers/cms/list_portlet_helper.rb',
  }.freeze

  MINIMUM_FILES_SWEPT = 100

  def engine_roots
    Cms::Engine.instance.config.eager_load_paths
               .map(&:to_s)
               .reject { |p| p.end_with?('assets') }
  end

  def zeitwerk_expected_constant(root, file)
    file.sub("#{root}/", '').sub(/\.rb\z/, '').camelize
  end

  test "the application eager loads without raising" do
    assert_nothing_raised do
      Rails.application.eager_load!
    end
  end

  test "the engine contributes its app directories to eager loading" do
    roots = engine_roots
    %w[app/controllers app/models app/portlets app/helpers].each do |expected|
      assert roots.any? { |r| r.end_with?(expected) },
             "#{expected} is not in the engine's eager_load_paths, so nothing in it " +
             "is loaded at boot and the sweep below cannot see it. Roots: #{roots.inspect}"
    end
  end

  test "every file in the engine's eager-load roots defines the constant its path implies" do
    Rails.application.eager_load!

    swept = 0
    mismatches = {}

    engine_roots.each do |root|
      Dir.glob(File.join(root, '**', '*.rb')).sort.each do |file|
        swept += 1
        expected = zeitwerk_expected_constant(root, file)
        begin
          expected.constantize
        rescue NameError, LoadError
          mismatches[expected] = file.sub("#{Rails.root}/../../", '')
        end
      end
    end

    assert swept >= MINIMUM_FILES_SWEPT,
           "only #{swept} files swept, expected at least #{MINIMUM_FILES_SWEPT} -- " +
           "the engine's eager_load_paths have changed and this test is no longer " +
           "checking what it claims to"

    unexpected = mismatches.keys - KNOWN_ZEITWERK_MISMATCHES.keys
    assert unexpected.empty?,
           "#{unexpected.size} file(s) define a constant that does not match their path. " +
           "Each one is a Rails 6.0 boot failure under Zeitwerk. Fix the name or the " +
           "location -- do not add it to KNOWN_ZEITWERK_MISMATCHES:\n  " +
           unexpected.map { |c| "#{c} <- #{mismatches[c]}" }.join("\n  ")

    fixed = KNOWN_ZEITWERK_MISMATCHES.keys - mismatches.keys
    assert fixed.empty?,
           "these are recorded as known Zeitwerk mismatches but now resolve correctly. " +
           "Remove them from KNOWN_ZEITWERK_MISMATCHES so the list stays honest about " +
           "how much 6.0 work is left: #{fixed.join(', ')}"
  end

  test "the engine's core Cms constants resolve after eager loading" do
    Rails.application.eager_load!

    %w[
      Cms::Page Cms::Section Cms::HtmlBlock Cms::Portlet Cms::User Cms::Group
      Cms::Attachment Cms::Category Cms::Connector Cms::SectionNode Cms::Task
      Cms::PageRoute Cms::ContentType Cms::Engine
    ].each do |name|
      assert_nothing_raised("#{name} should resolve after eager loading") do
        name.constantize
      end
    end
  end
end
