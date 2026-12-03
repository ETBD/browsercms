require 'active_record'

# Rails 4.2's column_spec mutates true.inspect/false.inspect, which Ruby 2.7 freezes, so the dumper
# silently skipped every table with a boolean default. This builds a new string instead.
#
# 4.2 only: 5.0 fixed the bug and changed the signature to column_spec(column). Applied there, this
# override wins and every table silently fails to dump (test/unit/schema_dumper_test.rb catches it).
# Delete this file with 4.2 support rather than widening the guard.
if ActiveRecord::VERSION::MAJOR < 5
  module ActiveRecord
    module ConnectionAdapters
      module ColumnDumper

        def column_spec(column, types)
          spec = prepare_column_options(column, types)
          (spec.keys - [:name, :type]).each { |k| spec[k] = "#{k}: #{spec[k]}" }
          spec
        end

      end
    end
  end
end
