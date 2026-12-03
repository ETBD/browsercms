require 'test_helper'

# The after_save touch when lock_version moved underneath the record: 4.2 ignored it, 5.0 raises,
# so sync_locking_column_before_touch resyncs first. CMS-435's conflict check is further down.
class VersioningLockingTest < ActiveSupport::TestCase

  def setup
    @page = create(:page, name: "Locking Test Page")
  end

  def db_lock_version(page)
    Cms::Page.connection
             .select_value("SELECT lock_version FROM cms_pages WHERE id = #{page.id}")
             .to_i
  end

  # What a child update does to its parent: bump lock_version without telling the object.
  def bump_lock_version_behind_its_back(page)
    Cms::Page.connection.update(
      "UPDATE cms_pages SET lock_version = lock_version + 1 WHERE id = #{page.id}"
    )
  end

  test "optimistic locking is actually enabled on versioned content" do
    assert @page.locking_enabled?,
           "Cms::Page has no lock_version, so the after_save touch cannot go stale"
  end

  test "saving a record whose lock_version moved underneath it does not raise" do
    before = db_lock_version(@page)
    bump_lock_version_behind_its_back(@page)
    assert_equal before, @page.lock_version,
                 "precondition: the in-memory object should still be holding the old value"
    assert_equal before + 1, db_lock_version(@page),
                 "precondition: the database should have moved on"

    @page.name = "Renamed While Stale"

    assert_nothing_raised do
      @page.save!
    end
  end

  test "the save still persists when the lock_version moved underneath it" do
    bump_lock_version_behind_its_back(@page)

    @page.name = "Renamed While Stale"
    @page.save!

    assert_equal "Renamed While Stale", Cms::Page.find(@page.id).draft.name
  end

  test "the in-memory lock_version is resynced rather than left behind" do
    bump_lock_version_behind_its_back(@page)
    stale = @page.lock_version

    @page.name = "Renamed While Stale"
    @page.save!

    refute_equal stale, @page.lock_version,
                 "the touch should have re-read the locking column before writing"
    assert_equal db_lock_version(@page), @page.lock_version,
                 "in-memory and database lock_version should agree after the save"
  end

  test "the lock sync does nothing when the model has no locking column" do
    @page.stubs(:locking_enabled?).returns(false)

    assert_nothing_raised do
      @page.send(:sync_locking_column_before_touch)
    end
  end

  test "the lock sync leaves the attribute alone when the row has disappeared" do
    before = @page.lock_version
    Cms::Page.connection.execute("DELETE FROM cms_pages WHERE id = #{@page.id}")

    assert_nothing_raised do
      @page.send(:sync_locking_column_before_touch)
    end
    assert_equal before, @page.lock_version,
                 "a missing row should not overwrite the in-memory lock_version"
  end

  # --- CMS-435: a stale form save raises StaleObjectError. Gated on the caller assigning
  # lock_version: forms do; internal saves (PageComponent#save) are always behind and never do.
  # See docs/rails-upgrade/cms-435-optimistic-locking.md. ---

  test "a stale save raises rather than silently overwriting a concurrent edit" do
    editor_a = Cms::Page.find(@page.id).as_of_draft_version
    editor_b = Cms::Page.find(@page.id).as_of_draft_version

    editor_b.name = "Saved By Someone Else"
    editor_b.lock_version = editor_b.lock_version # what the form posts back
    editor_b.save!

    editor_a.name = "Saved By Us, Second, While Stale"
    editor_a.lock_version = editor_a.lock_version # a value that is now stale

    assert_raises(ActiveRecord::StaleObjectError) { editor_a.save! }
  end

  test "the first editor's content survives the conflicting second save" do
    editor_a = Cms::Page.find(@page.id).as_of_draft_version
    editor_b = Cms::Page.find(@page.id).as_of_draft_version

    editor_b.name = "Saved By Someone Else"
    editor_b.lock_version = editor_b.lock_version
    editor_b.save!

    editor_a.name = "Saved By Us, Second, While Stale"
    editor_a.lock_version = editor_a.lock_version
    assert_raises(ActiveRecord::StaleObjectError) { editor_a.save! }

    assert_equal "Saved By Someone Else", Cms::Page.find(@page.id).draft.name,
                 "the losing save must not have overwritten the winner"
  end

  test "a rejected save writes no version row" do
    editor_a = Cms::Page.find(@page.id).as_of_draft_version
    before = Cms::Page::Version.where(original_record_id: @page.id).count

    other = Cms::Page.find(@page.id).as_of_draft_version
    other.name = "Theirs"
    other.lock_version = other.lock_version
    other.save!

    after_their_save = Cms::Page::Version.where(original_record_id: @page.id).count
    assert_equal before + 1, after_their_save, "precondition: their save added one version"

    editor_a.name = "Ours"
    editor_a.lock_version = editor_a.lock_version
    assert_raises(ActiveRecord::StaleObjectError) { editor_a.save! }

    assert_equal after_their_save,
                 Cms::Page::Version.where(original_record_id: @page.id).count,
                 "the rejected save must not have inserted a version row"
  end

  # --- the value the form carries ---

  test "an object built from a version carries the content row's lock_version" do
    @page.name = "Moved Along"
    @page.save!
    expected = db_lock_version(@page)
    assert_operator expected, :>, 0, "precondition: the content row has moved off the default"

    draft = Cms::Page.find(@page.id).as_of_draft_version

    assert_equal expected, draft.lock_version,
                 "as_of_draft_version must carry the real lock_version, not the column default"
  end

  test "building a draft does not arm the conflict check" do
    draft = Cms::Page.find(@page.id).as_of_draft_version
    bump_lock_version_behind_its_back(@page)

    draft.name = "Changed Without Touching lock_version"

    assert_nothing_raised { draft.save! }
  end

  # --- the gate ---

  test "a stale save that never supplied a lock_version still proceeds" do
    bump_lock_version_behind_its_back(@page)

    @page.name = "Internal Cascade"

    assert_nothing_raised { @page.save! }
    assert_equal "Internal Cascade", Cms::Page.find(@page.id).draft.name
  end

  test "supplying a lock_version arms the check on the very same record" do
    bump_lock_version_behind_its_back(@page)
    stale = @page.lock_version

    @page.name = "Internal Cascade, But Declared"
    @page.lock_version = stale

    assert_raises(ActiveRecord::StaleObjectError) { @page.save! }
  end

  test "supplying a current lock_version saves normally" do
    draft = Cms::Page.find(@page.id).as_of_draft_version

    draft.name = "Ordinary Edit"
    draft.lock_version = draft.lock_version

    assert_nothing_raised { draft.save! }
    assert_equal "Ordinary Edit", Cms::Page.find(@page.id).draft.name
  end

  test "the check does not carry over to a later save of the same record" do
    draft = Cms::Page.find(@page.id).as_of_draft_version
    draft.name = "First"
    draft.lock_version = draft.lock_version
    draft.save!

    bump_lock_version_behind_its_back(@page)
    draft.name = "Second"

    assert_nothing_raised { draft.save! }
  end

  test "creating a record with a lock_version does not raise" do
    fresh = build(:page, name: "Brand New")
    fresh.lock_version = 0

    assert_nothing_raised { fresh.save! }
  end

  test "the conflict check applies to content blocks, not just pages" do
    block = create(:html_block, name: "Contested Block", content: "v1")
    block.content = "v2"
    block.save!

    editor_a = Cms::HtmlBlock.find(block.id).as_of_draft_version
    editor_b = Cms::HtmlBlock.find(block.id).as_of_draft_version

    editor_b.content = "theirs"
    editor_b.lock_version = editor_b.lock_version
    editor_b.save!

    editor_a.content = "ours"
    editor_a.lock_version = editor_a.lock_version

    assert_raises(ActiveRecord::StaleObjectError) { editor_a.save! }
    assert_equal "theirs", Cms::HtmlBlock.find(block.id).draft.content
  end

  # The only test that fails if the caller-supplied gate is removed: inline edits are always stale.
  test "the PageComponent inline-edit flow does not raise a false conflict" do
    page = create(:page, name: "Inline Host")
    block = create(:html_block, name: "Inline Block", content: "v1")
    page.add_content(block, "main")
    page.save!

    held_page = Cms::Page.find(page.id)
    Cms::HtmlBlock.find(block.id).update(content: "v2")

    assert_operator db_lock_version(held_page), :>, held_page.lock_version,
                    "precondition: the block update must have left the page behind"

    held_page.title = "Retitled Inline"

    assert_nothing_raised { held_page.save! }
  end

  # --- the "nothing to do" sides of the CMS-435 guards, which no other test reaches ---

  test "the conflict check does nothing when the model has no locking column" do
    @page.lock_version = db_lock_version(@page) - 1
    @page.stubs(:locking_enabled?).returns(false)

    assert_nothing_raised do
      @page.send(:check_for_stale_lock_version!)
    end
  end

  test "the conflict check does not raise when the row has disappeared" do
    @page.lock_version = db_lock_version(@page) - 1
    Cms::Page.connection.execute("DELETE FROM cms_pages WHERE id = #{@page.id}")

    assert_nothing_raised do
      @page.send(:check_for_stale_lock_version!)
    end
  end

  test "building a draft skips the lock_version read when locking is off" do
    @page.update(name: "Moved The Lock Version")
    assert_operator db_lock_version(@page), :>, 0,
                    "precondition: the row must have a lock_version worth skipping"
    version = Cms::Page.find(@page.id).draft
    Cms::Page.stubs(:locking_enabled?).returns(false)

    obj = version.build_object_from_version

    assert_equal @page.id, obj.id
    assert_equal 0, obj.lock_version,
                 "with locking off the content row must not be consulted"
  end

  test "building a draft leaves lock_version alone when the row has disappeared" do
    version = Cms::Page.find(@page.id).draft
    Cms::Page.connection.execute("DELETE FROM cms_pages WHERE id = #{@page.id}")

    obj = version.build_object_from_version

    assert_equal 0, obj.lock_version,
                 "a missing row must not write nil over the column default"
  end
end
