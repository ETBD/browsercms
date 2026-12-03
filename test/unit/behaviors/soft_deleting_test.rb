require 'test_helper'

# Covers what content_block_test.rb doesn't: the startup rescue, scope composition, and the
# delete_all/exists? overrides. Failures here are silent: deleted content shows, or deletes don't happen.
module Cms
  class SoftDeletingTest < ActiveSupport::TestCase

    def setup
      @kept = Cms::HtmlBlock.create!(name: "Kept", content: "a")
      @dropped = Cms::HtmlBlock.create!(name: "Dropped", content: "b")
      @dropped.destroy
    end

    def scoped_ids(relation)
      relation.where(id: [@kept.id, @dropped.id]).pluck(:id).sort
    end

    def row_count(id)
      Cms::HtmlBlock.connection.select_value(
        "SELECT count(*) FROM #{Cms::HtmlBlock.quoted_table_name} WHERE id = #{id}"
      ).to_i
    end

    # --- 1. the default scope exists at all ---

    test "the default scope survived the startup rescue" do
      assert Cms::HtmlBlock.uses_soft_delete?, "precondition"
      refute_empty Cms::HtmlBlock.default_scopes,
                   "no default scope is installed. soft_deleting.rb:33 rescued a " +
                   "StandardError while setting it and logged at debug level, so the " +
                   "only symptom is deleted content appearing everywhere."
      assert_match(/deleted/, Cms::HtmlBlock.all.to_sql,
                   "the scope is registered but is not filtering on `deleted`")
    end

    # --- 2. composition ---

    test "the default scope excludes deleted rows and unscoped brings them back" do
      assert_equal [@kept.id], scoped_ids(Cms::HtmlBlock)
      assert_equal [@kept.id, @dropped.id].sort, scoped_ids(Cms::HtmlBlock.unscoped)
      assert_equal [@kept.id, @dropped.id].sort, scoped_ids(Cms::HtmlBlock.with_deleted),
                   "with_deleted is just `unscoped` (soft_deleting.rb:49); if they ever " +
                   "diverge, one of the two call sites in the engine is wrong"
    end

    test "the default scope composes with a where chain in both directions" do
      both = [@kept.id, @dropped.id]

      assert_equal [@kept.id],
                   Cms::HtmlBlock.where(id: both).where(content: %w[a b]).pluck(:id),
                   "a chained where dropped the default scope"
      assert_equal [@kept.id],
                   Cms::HtmlBlock.where(content: %w[a b]).where(id: both).pluck(:id),
                   "order of chaining must not matter"
      assert_equal [@kept.id],
                   Cms::HtmlBlock.where(id: both).order(:id).limit(10).pluck(:id),
                   "order/limit must not drop it either"
    end

    test "not_deleted agrees with the default scope" do
      assert_equal [@kept.id], scoped_ids(Cms::HtmlBlock.not_deleted)
      assert_equal [@kept.id], scoped_ids(Cms::HtmlBlock.unscoped.not_deleted),
                   "not_deleted must stand on its own -- it is the only filter left " +
                   "once someone has called unscoped"
    end

    test "unscoped in block form reaches a deleted record" do
      found = Cms::HtmlBlock.unscoped { Cms::HtmlBlock.find(@dropped.id) }
      assert_equal @dropped.id, found.id
      assert found.deleted?
    end

    # --- 3. destroy writes a flag, and the row is still there ---

    test "destroy leaves the row in the table with deleted set" do
      assert_equal 1, row_count(@dropped.id),
                   "the row is gone -- destroy hard-deleted instead of marking"
      assert Cms::HtmlBlock.unscoped.find(@dropped.id).deleted?
    end

    # --- 4. delete_all does not delete, and delete_all! does ---

    test "delete_all soft-deletes and leaves every row in place" do
      target = Cms::HtmlBlock.create!(name: "DeleteAllTarget", content: "c")

      Cms::HtmlBlock.delete_all(["id = ?", target.id])

      assert_equal 1, row_count(target.id),
                   "delete_all is overridden to UPDATE deleted = true " +
                   "(soft_deleting.rb:52-54). If the row is gone, the override has been " +
                   "lost and every caller expecting a soft delete is now destroying data."
      assert Cms::HtmlBlock.unscoped.find(target.id).deleted?
    end

    test "delete_all! really deletes the row" do
      target = Cms::HtmlBlock.create!(name: "HardDeleteTarget", content: "d")
      assert_equal 1, row_count(target.id), "precondition"

      Cms::HtmlBlock.delete_all!("id = #{target.id}")

      assert_equal 0, row_count(target.id),
                   "delete_all! must reach ActiveRecord's delete_all. If this fails, " +
                   "check the alias/extend order at soft_deleting.rb:21-25."
    end

    # --- 5. exists? ---

    test "exists? respects the default scope" do
      assert_equal true, Cms::HtmlBlock.exists?(@kept.id)
      assert_equal false, Cms::HtmlBlock.exists?(@dropped.id),
                   "a soft-deleted record must not report as existing"
      assert_equal true, Cms::HtmlBlock.exists?(name: "Kept")
      assert_equal false, Cms::HtmlBlock.exists?(name: "Dropped")
    end

    # CHARACTERIZATION: the exists? override makes its argument required, so Model.exists? raises.
    # Not fixed: a default would also commit it to a full count instead of LIMIT 1.
    test "CHARACTERIZATION: exists? with no arguments raises instead of answering" do
      assert_raises(ArgumentError) { Cms::HtmlBlock.exists? }

      assert_equal true, Cms::HtmlBlock.where(id: @kept.id).exists?,
                   "the relation form is untouched by the override, which is why this " +
                   "has never been noticed"
      assert_equal true, Cms::HtmlBlock.where(id: @kept.id).any?
    end
  end
end
