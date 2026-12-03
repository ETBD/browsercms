require 'test_helper'

# Pins where hooks sit relative to versioning's replacement of the save call chain.
module Cms
  class VersioningCallChainTest < ActiveSupport::TestCase

    def version_rows(record)
      record.class.version_class.where(original_record_id: record.id)
    end

    # Fresh query: the in-memory version_comment is nil'd during save.
    def persisted_version_comment(record)
      record.class.find(record.id).draft.version_comment
    end

    # --- Q1: a failed validation produces no new version row ---

    test "Q1: a failed validation on update leaves no new version row" do
      block = Cms::HtmlBlock.create!(name: "Valid", content: "original")
      assert_equal 1, version_rows(block).count, "precondition: one version from the create"

      block.name = ""
      assert_equal false, block.save, "precondition: the record must actually be invalid"
      assert block.errors[:name].any?, "precondition: name is the validation that failed"

      assert_equal 1, version_rows(block).count,
                   "an invalid save must not write a version row. build_new_version is a " +
                   "before_save, which runs only after validation passes -- if it is ever " +
                   "moved to before_validation this fails."
    end

    test "Q1: a failed validation on update does not advance the draft" do
      block = Cms::HtmlBlock.create!(name: "Valid", content: "original")
      block.name = ""
      block.save

      fresh = Cms::HtmlBlock.find(block.id)
      assert_equal 1, fresh.draft.version
      assert_equal "Valid", fresh.name, "the invalid value must not have reached the table"
    end

    test "Q1: a failed validation on create writes no version row at all" do
      before = Cms::HtmlBlock.version_class.count

      block = Cms::HtmlBlock.new(name: "")
      assert_equal false, block.save
      refute block.persisted?

      assert_equal before, Cms::HtmlBlock.version_class.count,
                   "a record that never existed must not leave a version row behind"
    end

    test "Q1: a failed validation does not advance Page#latest_version" do
      page = create(:page, name: "Valid Page")
      assert_equal 1, page.latest_version, "precondition"

      page.name = ""
      assert_equal false, page.save

      assert_equal 1, Cms::Page.find(page.id).latest_version,
                   "latest_version is maintained by raw SQL -- if it ever runs outside " +
                   "the after_save it will drift past the newest real version row"
    end

    # --- Q2: version_comment reflects the changes from this save ---

    test "Q2: a new record's version is commented Created" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")
      assert_equal "Created", persisted_version_comment(block)
    end

    test "Q2: an update names only the attribute this save changed" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")

      fresh = Cms::HtmlBlock.find(block.id)
      fresh.name = "Second"
      fresh.save!

      assert_equal "Changed name", persisted_version_comment(block),
                   "content did not change in this save and must not be listed"
    end

    test "Q2: consecutive saves of one object each name only their own change" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")
      fresh = Cms::HtmlBlock.find(block.id)

      fresh.name = "Second"
      fresh.save!
      assert_equal "Changed name", persisted_version_comment(block)

      fresh.content = "bbb"
      fresh.save!
      assert_equal "Changed content", persisted_version_comment(block),
                   "the second save must not still be reporting the first save's change. " +
                   "This is the assertion that catches dirty state leaking between saves."
    end

    test "Q2: an explicit version_comment wins, and is consumed by one save" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")

      fresh = Cms::HtmlBlock.find(block.id)
      fresh.version_comment = "Fixed a typo"
      fresh.name = "Second"
      fresh.save!
      assert_equal "Fixed a typo", persisted_version_comment(block)

      fresh.content = "bbb"
      fresh.save!
      assert_equal "Changed content", persisted_version_comment(block),
                   "an explicit comment must apply to one save only"
    end

    # CHARACTERIZATION: build_object_from_version clears changes on self (the Version), not obj, so
    # draft objects (the CMS edit path) are dirty in every column. Not fixed: the fix also switches
    # on the skip-unchanged-save branch for the busiest write path.

    test "CHARACTERIZATION: a draft object is dirty in every column before anything is edited" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")

      draft_object = Cms::HtmlBlock.find(block.id).as_of_draft_version

      assert draft_object.changed?,
             "as_of_draft_version returned a clean object -- versioning.rb:39 may have " +
             "been fixed to clear obj's changes rather than the version record's."
      %w[name content id created_at updated_at].each do |attribute|
        assert_includes draft_object.changed, attribute,
                        "#{attribute} should be spuriously dirty on an untouched draft object"
      end
    end

    test "CHARACTERIZATION: saving a draft object comments every field, not the changed one" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")

      draft_object = Cms::HtmlBlock.find(block.id).as_of_draft_version
      draft_object.name = "Second"
      draft_object.save!

      comment = persisted_version_comment(block)
      assert_equal "Changed content, created_at, id, name, published, updated_at", comment,
                   "this is the CMS edit path's version comment. Only `name` changed."
      assert_includes comment, "id",
                      "`id` is not even a versioned column -- it is listed because " +
                      "build_object_from_version assigns it and never clears the flag"
    end

    test "CHARACTERIZATION: an unedited draft object still saves a new version" do
      block = Cms::HtmlBlock.create!(name: "First", content: "aaa")

      draft_object = Cms::HtmlBlock.find(block.id).as_of_draft_version
      assert draft_object.different_from_last_draft?,
             "the spurious dirty state makes this true for an object nothing has touched"

      assert_difference -> { version_rows(block).count }, 1 do
        draft_object.save!
      end
    end

    # --- Q3: a rolled-back transaction leaves no orphan version row ---

    test "Q3: ActiveRecord::Rollback leaves no orphan version row" do
      block = Cms::HtmlBlock.create!(name: "Original", content: "aaa")
      assert_equal 1, version_rows(block).count, "precondition"

      Cms::HtmlBlock.transaction do
        block.name = "Rolled back"
        block.save!
        assert_equal 2, version_rows(block).count,
                     "precondition: the version row must exist inside the transaction, " +
                     "or the rollback below proves nothing"
        raise ActiveRecord::Rollback
      end

      assert_equal 1, version_rows(block).count,
                   "the version INSERT must participate in the caller's transaction"
      assert_equal "Original", Cms::HtmlBlock.find(block.id).name
    end

    test "Q3: a raised exception leaves no orphan version row" do
      block = Cms::HtmlBlock.create!(name: "Original", content: "aaa")

      assert_raises(RuntimeError) do
        Cms::HtmlBlock.transaction do
          block.name = "Doomed"
          block.save!
          raise "something downstream failed"
        end
      end

      assert_equal 1, version_rows(block).count
      assert_equal "Original", Cms::HtmlBlock.find(block.id).name
    end

    # latest_version is raw SQL; it only rolls back because it shares the transaction's connection.
    test "Q3: a rollback also unwinds the raw-SQL latest_version update" do
      page = create(:page, name: "Original Page")
      assert_equal 1, page.latest_version, "precondition"

      Cms::Page.transaction do
        page.name = "Rolled back"
        page.save!
        assert_equal 2, Cms::Page.find(page.id).latest_version, "precondition"
        raise ActiveRecord::Rollback
      end

      assert_equal 1, Cms::Page.find(page.id).latest_version,
                   "latest_version would now point at a version row that does not exist"
      assert_equal 1, version_rows(page).count
    end
  end
end
