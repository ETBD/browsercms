require 'test_helper'
require 'stringio'

# Asserts dumped content: SchemaDumper rescues per-table errors into comments, so "doesn't raise"
# and "output isn't empty" both pass against a broken dump.
class SchemaDumperTest < ActiveSupport::TestCase

  # Rails skips its own bookkeeping tables, and which ones exist differs by version.
  IGNORED_BY_THE_DUMPER = %w[schema_migrations ar_internal_metadata].freeze

  # A core content table with all three boolean flags.
  CONTENT_TABLE = 'cms_html_blocks'.freeze

  def dump
    @dump ||= begin
      io = StringIO.new
      ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection, io)
      io.string
    end
  end

  def dumped_tables
    dump.scan(/create_table "([^"]+)"/).flatten
  end

  # --- the dump is complete ---

  test "every table in the database appears in the dump" do
    expected = ActiveRecord::Base.connection.tables - IGNORED_BY_THE_DUMPER
    missing = expected - dumped_tables

    assert missing.empty?,
           "#{missing.size} of #{expected.size} tables are missing from the dump. " +
           "A dump that silently drops tables is the B1 failure mode -- check " +
           "whether the column_spec override is being applied to a Rails that " +
           "does not want it. Missing: #{missing.first(10).join(', ')}"
  end

  test "no table is reported as undumpable" do
    failures = dump.scan(/# Could not dump table "([^"]+)" because of following (\w+)/)

    assert failures.empty?,
           "SchemaDumper rescued #{failures.size} per-table errors and wrote them " +
           "into the schema as comments, so the dump 'succeeded' while losing " +
           "those tables: " +
           failures.first(3).map { |t, e| "#{t} (#{e})" }.join(', ')
  end

  # Boolean defaults were the original crash (Ruby 2.7 frozen strings on the 4.2 dumper).
  test "boolean columns keep their defaults through the dump" do
    block = dump[/create_table "#{CONTENT_TABLE}".*?\n  end/m]
    assert block, "#{CONTENT_TABLE} was not dumped at all"

    %w[published deleted archived].each do |flag|
      assert_match(/t\.boolean\s+"#{flag}",\s+default: false/, block,
                   "#{CONTENT_TABLE}.#{flag} lost its `default: false` in the dump")
    end
  end

  test "the dump is loadable Ruby, not a file of comments" do
    assert dumped_tables.size > 50,
           "only #{dumped_tables.size} create_table statements in a #{dump.lines.size}-line " +
           "dump -- that ratio is what a rescued-into-comments failure looks like"
  end

  # --- the guard ---

  test "column_spec accepts the arity the running Rails calls it with" do
    expected = ActiveRecord::VERSION::MAJOR < 5 ? 2 : 1
    actual = ActiveRecord::Base.connection.method(:column_spec).arity

    assert_equal expected, actual,
                 "SchemaDumper on Rails #{ActiveRecord::VERSION::STRING} calls " +
                 "column_spec with #{expected} argument(s), but the method resolves " +
                 "to arity #{actual}. Every table will fail to dump, and the dump " +
                 "will still exit successfully."
  end

  test "the column_spec override applies on 4.2 and only on 4.2" do
    source = ActiveRecord::Base.connection.method(:column_spec).source_location.first
    patched = source.include?('cms/extensions')

    if ActiveRecord::VERSION::MAJOR < 5
      assert patched,
             "the 4.2 frozen-string workaround is not in effect (column_spec came " +
             "from #{source}). Boolean-default tables will be dropped from db/schema.rb."
    else
      refute patched,
             "the 4.2 workaround is being applied to Rails " +
             "#{ActiveRecord::VERSION::STRING}, which fixed the underlying bug and " +
             "changed column_spec's signature. Narrow the guard in " +
             "lib/cms/extensions/active_record/connection_adapters/abstract/schema_dumper.rb."
    end
  end
end
