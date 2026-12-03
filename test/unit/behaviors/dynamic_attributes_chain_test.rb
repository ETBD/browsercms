require 'test_helper'

ActiveRecord::Base.connection.instance_eval do
  drop_table(:chain_things) if table_exists?(:chain_things)
  drop_table(:chain_thing_attributes) if table_exists?(:chain_thing_attributes)
  create_table(:chain_things) do |t|
    t.string :name
    t.timestamps null: true
  end
  create_table(:chain_thing_attributes) do |t|
    t.integer :chain_thing_id
    t.string :name
    t.text :value
  end
end

# Top level, not under Cms: namespaces_test.rb treats Cms constants as engine surface.
class ChainThing < ActiveRecord::Base
  has_dynamic_attributes
end

class DynamicAttributesChainTest < ActiveSupport::TestCase

  def setup
    @thing = ChainThing.create!(name: "Real Column")
    @thing.price = 42
    @thing.save!
    @reloaded = ChainThing.find(@thing.id)
  end

  # --- paths that work ---

  # [] uses an implicit receiver, so it reaches the private read_attribute alias (see below).
  test "[] reads a dynamic attribute and a real column alike" do
    assert_equal "42", @reloaded['price']
    assert_equal "Real Column", @reloaded['name']
  end

  test "[]= writes a dynamic attribute that survives save and reload" do
    @reloaded['price'] = 99
    @reloaded.save!

    assert_equal "99", ChainThing.find(@thing.id)['price'],
                 "the []= path goes through write_attribute_with_dynamic_attributes " +
                 "and then save_modified_dynamic_attributes (dynamic_attributes.rb:266)"
  end

  test "assign_attributes sets dynamic attributes and real columns in one call" do
    @reloaded.assign_attributes(price: 7, name: "Renamed")
    @reloaded.save!

    fresh = ChainThing.find(@thing.id)
    assert_equal "7", fresh.price, "the dynamic half"
    assert_equal "Renamed", fresh.name, "the real-column half, in the same call"
  end

  test "a dynamic attribute is absent from #attributes" do
    refute @reloaded.attributes.key?('price'),
           "dynamic attributes live in a separate table and are not columns. Anything " +
           "iterating #attributes -- serializers, the version builder, form helpers -- " +
           "will not see them, which is the design, not a defect."
    assert @reloaded.attributes.key?('name')
  end

  # CHARACTERIZATION 1: read_attribute/write_attribute become private (they alias private
  # methods; the explicit `private` in has_dynamic_attributes is a red herring), and
  # method_missing turns an explicit-receiver call into nil instead of an error.

  test "CHARACTERIZATION: read_attribute is public on an ordinary model and private here" do
    assert Cms::HtmlBlock.new.respond_to?(:read_attribute),
           "ActiveRecord's read_attribute is public API"
    refute @reloaded.respond_to?(:read_attribute),
           "has_dynamic_attributes privatised it -- the alias inherits the visibility " +
           "of read_attribute_with_dynamic_attributes, which is private from " +
           "dynamic_attributes.rb:261"
    refute @reloaded.respond_to?(:write_attribute)
  end

  test "CHARACTERIZATION: read_attribute answers nil instead of the value or an error" do
    assert_nil @reloaded.read_attribute('price'),
               "not the value, and not a NoMethodError -- method_missing rescued the " +
               "private-method error and looked up a dynamic attribute named " +
               "'read_attribute'"
    assert_nil @reloaded.read_attribute('name'),
               "a real column answers nil through this path too, which is the clearer " +
               "statement of the problem"
    assert_equal "42", @reloaded['price'],
                 "while the implicit-receiver path is correct throughout"
  end

  # CHARACTERIZATION 2: only read_attribute is aliased, not _read_attribute. Benign today;
  # portlets would go blank if Rails ever resolved attributes through it.
  test "CHARACTERIZATION: _read_attribute does not see dynamic attributes" do
    assert @reloaded.respond_to?(:_read_attribute, true),
           "precondition: both bundles have it"

    assert_equal "Real Column", @reloaded.send(:_read_attribute, 'name'),
                 "real columns resolve, so the method itself is working"
    assert_nil @reloaded.send(:_read_attribute, 'price'),
               "the dynamic attribute does not. Only `read_attribute` was aliased " +
               "(dynamic_attributes.rb:195-196); `_read_attribute` was not."
  end

  # CHARACTERIZATION 3: nonversioned_class calls sub! on the frozen Class#name, so it raises in
  # the Version case it exists for. Unreachable here: portlets are not versioned.

  test "nonversioned_class returns an ordinary class unchanged" do
    assert_equal ChainThing, @reloaded.send(:nonversioned_class, ChainThing)
  end

  test "CHARACTERIZATION: nonversioned_class raises on the Version class it is for" do
    error = assert_raises(FrozenError) do
      @reloaded.send(:nonversioned_class, Cms::HtmlBlock::Version)
    end
    assert_match(/can't modify frozen String/, error.message)

    assert_equal "Cms::HtmlBlock::Version", Cms::HtmlBlock::Version.name,
                 "and the class's own name survived -- which it would not have before " +
                 "Ruby froze it, since sub! would have renamed the class in place"
  end

  # CHARACTERIZATION 4: no respond_to_missing?, so respond_to? and try miss dynamic attributes.
  # Not fixable without declaring the attributes, which is a redesign.
  test "CHARACTERIZATION: respond_to? says no to a dynamic attribute that works" do
    assert_equal "42", @reloaded.price, "precondition: method_missing answers it"

    refute @reloaded.respond_to?(:price),
           "respond_to_missing? is not implemented (dynamic_attributes.rb has no " +
           "definition of it), so respond_to? and method_missing disagree"
    refute @reloaded.respond_to?(:price=)

    assert_nil @reloaded.try(:price),
               "this is the consequence that bites: try consults respond_to? first, " +
               "so it returns nil for an attribute that is right there"
  end
end
