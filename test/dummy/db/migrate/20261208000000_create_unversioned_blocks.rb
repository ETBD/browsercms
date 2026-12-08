class CreateUnversionedBlocks < ActiveRecord::Migration
  def change
    create_content_table :unversioned_blocks, versioned: false
  end
end
