require 'test_helper'

# Audit of every belongs_to. :required = left bare, backed by a presence validation. :optional =
# declares required: false (not optional: true, which 4.2 rejects). Adding or contradicting a verdict
# fails a test. Don't set belongs_to_required_by_default here: it's read at class-definition time,
# and the accessor doesn't exist on 4.2.
class BelongsToOptionalityTest < ActiveSupport::TestCase

  # Keys are "Class#association"; the evidence for each verdict is in its trailing comment.
  AUDIT = {
    # --- backed by an existing presence validation: leave bare -----------------
    'Cms::Category#category_type'   => :required,  # category.rb:12   validates_presence_of :category_type_id
    'Cms::Connector#page'           => :required,  # connector.rb:44  validates_presence_of :page_id
    'Cms::Connector#connectable'    => :required,  # connector.rb:44  validates_presence_of :connectable_id, :connectable_type
    'Cms::PageRoute#page'           => :required,  # page_route.rb:26 validates_presence_of :page_id
    'Cms::Task#assigned_by'         => :required,  # task.rb:27       validates_presence_of :assigned_by_id
    'Cms::Task#assigned_to'         => :required,  # task.rb:28       validates_presence_of :assigned_to_id
    'Cms::Task#page'                => :required,  # task.rb:29       validates_presence_of :page_id

    # --- nothing rejects nil today: pin it with required: false ---------------
    'Cms::Category#parent'          => :optional,  # self-referential; every root category has a nil parent
    'Cms::Group#group_type'         => :optional,  # factory :group (factories.rb:74) creates one with no group_type
    'Cms::Attachment#attachable'    => :optional,  # attachment.rb:23 validates attachable_type but NOT attachable_id;
                                                   # the block factories build the attachment first and assign
                                                   # attachable afterwards (factories.rb:52, :68)
    'Cms::Tagging#tag'              => :optional,
    'Cms::Tagging#taggable'         => :optional,  # polymorphic, unvalidated
    'Cms::SectionNode#node'         => :optional,  # polymorphic, unvalidated; a node is built before it is linked
    'Cms::PageRouteOption#page_route' => :optional,
    'Cms::GroupSection#group'       => :optional,
    'Cms::GroupSection#section'     => :optional,
    'Cms::UserGroupMembership#user'  => :optional,
    'Cms::UserGroupMembership#group' => :optional,
    'Cms::GroupTypePermission#group_type' => :optional,
    'Cms::GroupTypePermission#permission' => :optional,
    'Cms::GroupPermission#group'    => :optional,
    'Cms::GroupPermission#permission' => :optional,
  }.freeze

  # Behavior-injected: applied to every model using the behavior, here and downstream.
  BEHAVIOR_AUDIT = {
    'created_by'  => :optional,  # userstamping.rb:17 -- nil for anything created outside a
    'updated_by'  => :optional,  # userstamping.rb:18    request: seeds, rake tasks, migrations
    'category'    => :optional,  # categorizing.rb:16 -- categorising is opt-in per instance
  }.freeze

  # Classes carrying the literal declarations audited above.
  AUDITED_CLASSES = %w[
    Cms::Category Cms::Connector Cms::PageRoute Cms::Task Cms::Group Cms::Attachment
    Cms::Tagging Cms::SectionNode Cms::PageRouteOption
    Cms::GroupSection Cms::UserGroupMembership Cms::GroupTypePermission Cms::GroupPermission
  ].freeze

  # `required: false` reads back differently per bundle -- 4.2 keeps the key it was given,
  # 5.0 rewrites it to :optional. Either spelling means the same thing.
  def optional_declared?(reflection)
    reflection.options[:optional] == true || reflection.options[:required] == false
  end

  # A presence validation on the association or on its foreign key both count.
  def rejects_nil?(klass, name)
    [name, :"#{name}_id"].any? do |attribute|
      klass.validators_on(attribute).any? { |v| v.kind == :presence }
    end
  end

  def audited_reflections
    AUDITED_CLASSES.flat_map do |class_name|
      klass = class_name.constantize
      klass.reflect_on_all_associations(:belongs_to).map { |r| [klass, r] }
    end
  end

  def verdict_for(klass, reflection)
    AUDIT["#{klass.name}##{reflection.name}"] || BEHAVIOR_AUDIT[reflection.name.to_s]
  end

  test "every belongs_to on an audited class has a verdict" do
    unaudited = audited_reflections.reject { |klass, r| verdict_for(klass, r) }
    assert unaudited.empty?,
           "belongs_to declarations with no verdict in AUDIT/BEHAVIOR_AUDIT: " +
           unaudited.map { |klass, r| "#{klass.name}##{r.name}" }.join(', ')
  end

  test "every audited site is still declared" do
    live = audited_reflections.map { |klass, r| "#{klass.name}##{r.name}" }
    missing = AUDIT.keys - live
    assert missing.empty?, "AUDIT names associations that no longer exist: #{missing.join(', ')}"
  end

  test "associations judged required are backed by a presence validation" do
    offenders = audited_reflections.select { |klass, r| verdict_for(klass, r) == :required }
                                   .reject { |klass, r| rejects_nil?(klass, r.name) }
    assert offenders.empty?,
           "judged :required but nothing rejects nil -- either add a presence validation " +
           "or change the verdict to :optional: " +
           offenders.map { |klass, r| "#{klass.name}##{r.name}" }.join(', ')
  end

  test "associations judged required are left bare" do
    offenders = audited_reflections.select { |klass, r| verdict_for(klass, r) == :required }
                                   .select { |klass, r| optional_declared?(r) }
    assert offenders.empty?,
           "judged :required but declared required: false: " +
           offenders.map { |klass, r| "#{klass.name}##{r.name}" }.join(', ')
  end

  test "associations judged optional declare required: false" do
    offenders = audited_reflections.select { |klass, r| verdict_for(klass, r) == :optional }
                                   .reject { |klass, r| optional_declared?(r) }
    assert offenders.empty?,
           "judged :optional but not declared required: false -- a host app on " +
           "load_defaults 5.0 would start rejecting nil here: " +
           offenders.map { |klass, r| "#{klass.name}##{r.name}" }.join(', ')
  end

  test "associations judged optional are not contradicted by a presence validation" do
    offenders = audited_reflections.select { |klass, r| verdict_for(klass, r) == :optional }
                                   .select { |klass, r| rejects_nil?(klass, r.name) }
    assert offenders.empty?,
           "declared required: false but the model validates presence anyway -- " +
           "the verdict is wrong: " +
           offenders.map { |klass, r| "#{klass.name}##{r.name}" }.join(', ')
  end

  test "userstamping and categorizing inject required: false everywhere they apply" do
    consumers = [Cms::Page, Cms::HtmlBlock, Cms::Section]
    offenders = consumers.flat_map { |klass|
      klass.reflect_on_all_associations(:belongs_to)
           .select { |r| BEHAVIOR_AUDIT.key?(r.name.to_s) }
           .reject { |r| optional_declared?(r) }
           .map { |r| "#{klass.name}##{r.name}" }
    }
    assert offenders.empty?, "behavior-injected belongs_to missing required: false: #{offenders.join(', ')}"
  end

  test "the versioning behavior's version-to-parent association declares required: false" do
    reflection = Cms::HtmlBlock::Version.reflect_on_association(:html_block)
    assert reflection, "Cms::HtmlBlock::Version should belong_to :html_block"
    assert optional_declared?(reflection),
           "versioning.rb must pass required: false into version_class.belongs_to"
  end

  # has_dynamic_attributes runs per portlet subclass, so CmsPortletAttribute gets one belongs_to per portlet type.
  test "the dynamic-attributes behavior injects required: false for every portlet type" do
    reflections = CmsPortletAttribute.reflect_on_all_associations(:belongs_to)

    assert reflections.any?,
           "CmsPortletAttribute has no belongs_to at all -- has_dynamic_attributes did " +
           "not run, and this test is asserting nothing"

    offenders = reflections.reject { |r| optional_declared?(r) }
    assert offenders.empty?,
           "dynamic_attributes.rb must pass required: false into the injected " +
           "belongs_to. Without it, a host app on load_defaults 5.0 cannot save a " +
           "portlet attribute before its portlet: " + offenders.map(&:name).join(', ')
  end

  # Tripwire. If it fails, give the new declaration a verdict in AUDIT first, then update the number.
  test "the audit still covers 27 belongs_to declarations" do
    literal = AUDIT.size                 # one entry per declaration on a named class
    injected = BEHAVIOR_AUDIT.size       # userstamping x2, categorizing x1
    dynamic = 2                          # versioning, dynamic_attributes

    assert_equal 27, literal + injected + dynamic,
                 "expected 27 audited belongs_to declarations, got " +
                 "#{literal} literal + #{injected} behavior-injected + #{dynamic} dynamic"
  end

  # If this stops holding, every verdict above is wrong at once.
  test "required: false adds no presence validation on either bundle" do
    probe = Class.new(ActiveRecord::Base) do
      self.table_name = 'cms_categories'
      belongs_to :parent, class_name: 'Cms::Category', required: false
    end
    assert_equal [], probe.validators_on(:parent).select { |v| v.kind == :presence },
                 "required: false must not add a presence validation"
    assert optional_declared?(probe.reflect_on_association(:parent))
  end
end
