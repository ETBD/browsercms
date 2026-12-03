require 'test_helper'

# The only test of acts_as_list's Symbol :scope form; no engine model uses it since Cms::FormField went.

# Top level, not under Cms (see namespaces_test.rb).
ActiveRecord::Base.connection.instance_eval do
  drop_table(:scoped_list_items) if table_exists?(:scoped_list_items)
  create_table(:scoped_list_items) do |t|
    t.integer :todo_list_id
    t.integer :position
  end
end

# The documented spelling: a bare association name.
class ScopedListItem < ActiveRecord::Base
  self.table_name = 'scoped_list_items'
  acts_as_list :scope => :todo_list
end

# Already ends in _id; must not become todo_list_id_id.
class PreSuffixedScopedListItem < ActiveRecord::Base
  self.table_name = 'scoped_list_items'
  acts_as_list :scope => :todo_list_id
end

class ActsAsListTest < ActiveSupport::TestCase

  def teardown
    ScopedListItem.delete_all
  end

  # --- the generated condition ---

  test "a Symbol scope generates a condition naming the foreign key" do
    item = ScopedListItem.new(:todo_list_id => 7)
    assert_equal "todo_list_id = 7", item.scope_condition
  end

  test "a Symbol scope generates IS NULL rather than `= ` when the key is nil" do
    item = ScopedListItem.new(:todo_list_id => nil)
    assert_equal "todo_list_id IS NULL", item.scope_condition
  end

  test "`_id` is appended once, whether or not the caller wrote it" do
    assert_equal ScopedListItem.new(:todo_list_id => 7).scope_condition,
                 PreSuffixedScopedListItem.new(:todo_list_id => 7).scope_condition,
                 "acts_as_list.rb:35 appends `_id` only when the symbol does not " +
                 "already end in it. Doubling it would scope on a column that does " +
                 "not exist."
  end

  # --- the condition in a real query ---

  test "positions are numbered within a scope, not across the table" do
    first_in_one = ScopedListItem.create!(:todo_list_id => 1)
    second_in_one = ScopedListItem.create!(:todo_list_id => 1)
    first_in_two = ScopedListItem.create!(:todo_list_id => 2)

    assert_equal 0, first_in_one.position
    assert_equal 1, second_in_one.position
    assert_equal 0, first_in_two.position,
                 "a second list must start its own numbering. Sharing one sequence " +
                 "means the scope was not applied."
  end

  test "neighbour lookups do not cross the scope" do
    top = ScopedListItem.create!(:todo_list_id => 1)
    bottom = ScopedListItem.create!(:todo_list_id => 1)
    other_list = ScopedListItem.create!(:todo_list_id => 2)

    assert_equal bottom, top.lower_item
    assert_equal top, bottom.higher_item
    assert_nil other_list.lower_item,
               "other_list is alone in list 2. A neighbour here means the WHERE " +
               "clause lost its scope and the whole table is one list."
    assert_nil other_list.higher_item
  end

  test "moving an item renumbers only its own list" do
    top = ScopedListItem.create!(:todo_list_id => 1)
    bottom = ScopedListItem.create!(:todo_list_id => 1)
    untouched = ScopedListItem.create!(:todo_list_id => 2)

    bottom.move_to_top

    assert_equal 0, bottom.reload.position
    assert_equal 1, top.reload.position
    assert_equal 0, untouched.reload.position,
                 "increment_positions_on_higher_items runs an UPDATE built from " +
                 "scope_condition. An unscoped one would push list 2 down too."
  end
end
