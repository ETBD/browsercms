require 'test_helper'

ActiveRecord::Base.connection.instance_eval do
  drop_table(:nonversioned_publishables) if table_exists?(:nonversioned_publishables)
  create_table(:nonversioned_publishables) do |t|
    t.string :name
    t.boolean :published, :default => false
  end
end

class NonversionedPublishable < ActiveRecord::Base
  self.table_name = 'nonversioned_publishables'
  is_publishable
end

class PublishingSqlTest < ActiveSupport::TestCase

  # Deliberately not `reload`, and deliberately not the model. This reads the column
  # straight out of the table, so no scope, no attribute cache and no in-memory
  # assignment can stand in for the write actually having happened.
  def column_in_db(klass, id, column)
    klass.connection.select_value(
      "SELECT #{column} FROM #{klass.quoted_table_name} WHERE id = #{id}"
    )
  end

  def published_in_db?(klass, id)
    value = column_in_db(klass, id, 'published')
    # 4.2's PG adapter hands back "t"/"f"; 5.0's hands back true/false. Both bundles
    # run this file, so normalise rather than assert on the adapter's typecasting.
    [true, 't', 'true', 1, '1'].include?(value)
  end

  # ---------------------------------------------------------------------------
  # The versioned branch (publishing.rb:125-141) -- every content type in the engine
  # ---------------------------------------------------------------------------

  test "publish! promotes the draft's values onto the live row in the database" do
    block = Cms::HtmlBlock.create!(name: "v1", content: "first", publish_on_save: true)

    draft = Cms::HtmlBlock.find(block.id)
    draft.name = "v2"
    draft.save_draft
    assert_equal "v1", column_in_db(Cms::HtmlBlock, block.id, 'name'),
                 "precondition: a draft must not have touched the live row"

    Cms::HtmlBlock.find(block.id).publish!

    assert_equal "v2", column_in_db(Cms::HtmlBlock, block.id, 'name'),
                 "publish! copies each versioned column from the draft onto the main " +
                 "record with update_column (publishing.rb:135-137). If this fails the " +
                 "draft was marked published without its content going live."
    assert published_in_db?(Cms::HtmlBlock, block.id)
  end

  test "publish! marks the draft version row published, not just the live row" do
    block = Cms::HtmlBlock.create!(name: "v1", content: "first", publish_on_save: false)
    refute published_in_db?(Cms::HtmlBlock, block.id), "precondition"

    Cms::HtmlBlock.find(block.id).publish!

    draft_row = Cms::HtmlBlock::Version.where(original_record_id: block.id)
                                       .order(:version).last
    assert draft_row.published?,
           "both halves are written -- the version row via `d.update` and the live " +
           "row via update_column. A fix that only does one leaves the two disagreeing."
  end

  # publishing.rb:97-98 documents this: "This will not create a new version, and will
  # not persist changes made to a record." Nothing asserted it.
  test "publish! creates no new version row" do
    block = Cms::HtmlBlock.create!(name: "v1", content: "first", publish_on_save: false)
    before = Cms::HtmlBlock::Version.where(original_record_id: block.id).count

    Cms::HtmlBlock.find(block.id).publish!

    assert_equal before, Cms::HtmlBlock::Version.where(original_record_id: block.id).count,
                 "publishing is a state change, not an edit. A new version row here " +
                 "means every publish inflates the history."
  end

  test "publish! returns false and writes nothing when there is nothing to publish" do
    block = Cms::HtmlBlock.create!(name: "v1", content: "first", publish_on_save: true)
    assert published_in_db?(Cms::HtmlBlock, block.id), "precondition: already live"
    before = column_in_db(Cms::HtmlBlock, block.id, 'updated_at')

    assert_equal false, Cms::HtmlBlock.find(block.id).publish!,
                 "the guard at publishing.rb:130 short-circuits an already-live record"
    assert_equal before, column_in_db(Cms::HtmlBlock, block.id, 'updated_at'),
                 "a no-op publish must not touch the row"
  end

  test "publish! flips published in the database for a non-versioned record" do
    record = NonversionedPublishable.create!(name: "A", publish_on_save: false)
    refute published_in_db?(NonversionedPublishable, record.id), "precondition"

    assert_equal true, NonversionedPublishable.find(record.id).publish!

    assert published_in_db?(NonversionedPublishable, record.id),
           "the hand-built UPDATE at publishing.rb:159-164 did not land."
  end

  # The WHERE clause of that UPDATE is assembled by string interpolation. A record
  # published one row at a time is the normal case; a record that publishes the whole
  # table is the failure mode, and it would look identical from the published record.
  test "publish! on a non-versioned record touches only that row" do
    target = NonversionedPublishable.create!(name: "Target", publish_on_save: false)
    bystander = NonversionedPublishable.create!(name: "Bystander", publish_on_save: false)

    NonversionedPublishable.find(target.id).publish!

    assert published_in_db?(NonversionedPublishable, target.id)
    refute published_in_db?(NonversionedPublishable, bystander.id),
           "the interpolated WHERE published more than it was asked to"
  end

  test "publish raises a programming error from publish!" do
    block = Cms::HtmlBlock.create!(name: "v1", content: "first", publish_on_save: false)
    block.stubs(:publish!).raises(NoMethodError, "undefined method `quote_value'")

    assert_raises(NoMethodError) { block.publish }
    refute published_in_db?(Cms::HtmlBlock, block.id)
  end

  test "save raises when publishing on save fails, and rolls back the draft" do
    block = Cms::HtmlBlock.create!(name: "v1", content: "first")
    Cms::HtmlBlock.any_instance.stubs(:publish!).raises(ArgumentError, "wrong number of arguments")

    editing = Cms::HtmlBlock.find(block.id)
    editing.content = "second"
    assert_raises(ArgumentError) { editing.save }

    assert_equal 1, Cms::HtmlBlock.find(block.id).draft.version,
                 "the draft saved before the failed publish should be rolled back with it"
  end

  test "publishing a page raises when a connected block fails to publish" do
    page = create(:page, section: root_section, publish_on_save: true)
    create(:html_block, connect_to_page_id: page.id, connect_to_container: "main")
    page = Cms::Page.find(page.id)
    assert page.draft?, "precondition: connecting the block left an unpublished page draft"

    Cms::HtmlBlock.any_instance.stubs(:publish!).raises(NoMethodError, "boom")

    assert_raises(NoMethodError) { page.publish! }
    assert Cms::Page.find(page.id).draft?,
           "the page publish should be rolled back with the block's"
  end

  test "publish! on a new record warns and publishes nothing" do
    record = NonversionedPublishable.new(name: "Never Saved")

    assert_equal false, record.publish!
    refute record.persisted?,
           "publishing.rb:121's deprecation says this no longer saves the record"
  end
end
