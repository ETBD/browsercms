class Dummy::UnversionedBlock < ActiveRecord::Base
  acts_as_content_block versioned: false, publishable: false
  content_module :testing
  self.table_name = :unversioned_blocks
end
