require 'test_helper'

module Cms
  class SectionNodesControllerTest < ActionController::TestCase
    tests Cms::SectionNodesController
    include Cms::ControllerTestHelper

    def setup
      given_there_is_a_cmsadmin
      login_as_cms_admin
      given_there_is_a_sitemap

      @folder = create(:section, parent: root_section, name: "Folder",
                       groups: root_section.groups)
      @other_folder = create(:section, parent: root_section, name: "Other Folder",
                             groups: root_section.groups)

      @first = create(:page, section: @folder, name: "First")
      @second = create(:page, section: @folder, name: "Second")
      @third = create(:page, section: @folder, name: "Third")
    end

    def node_for(record)
      record.section_node
    end

    def move(node, target_parent, position = nil)
      params = {id: node.id, target_node_id: node_for(target_parent).id}
      params[:position] = position unless position.nil?
      put :move_to_position, params: params
    end

    def updated_ids
      JSON.parse(response.body).fetch('updated_values').map(&:first)
    end

    # --- the endpoint works at all --------------------------------------------

    test "move_to_position moves a node to the requested position" do
      move(node_for(@third), @folder, 0)

      assert_response :success
      body = JSON.parse(response.body)
      assert_equal true, body['success'], body.inspect
      assert_equal 0, node_for(@third).reload.position
    end

    test "move_to_position with no position moves the node to the end" do
      move(node_for(@first), @other_folder)

      assert_response :success
      assert_equal true, JSON.parse(response.body)['success']
      assert_equal node_for(@other_folder).id, node_for(@first).reload.parent_id,
                   "the node should now live under the target folder"
    end

    test "move_to_position reports the siblings that need repositioning" do
      move(node_for(@third), @folder, 0)

      assert_includes updated_ids, node_for(@first).id
      assert_includes updated_ids, node_for(@second).id
      assert_includes updated_ids, node_for(@third).id
    end

    # CHARACTERIZATION of a known bug: the rescue builds its message from node_to_move and
    # target_parent, which are nil when their find raised. Flip these when it is fixed.
    test "CHARACTERIZATION: an unknown target_node_id escapes the rescue" do
      assert_raises(NoMethodError) do
        put :move_to_position, params: {id: node_for(@first).id, target_node_id: -1}
      end
    end

    test "CHARACTERIZATION: an unknown id escapes the rescue the same way" do
      assert_raises(NoMethodError) do
        put :move_to_position, params: {id: -1, target_node_id: node_for(@folder).id}
      end
    end

    # --- the dedupe -----------------------------------------------------------

    test "a move within one folder reports each sibling once" do
      move(node_for(@third), @folder, 0)

      ids = updated_ids
      duplicates = ids.select { |id| ids.count(id) > 1 }.uniq
      assert_empty duplicates,
                   "each node must appear once. Duplicates mean the dedupe in " +
                   "nodes_to_update_on_success is back inside the parentheses, where " +
                   "it cannot see across the two halves: #{ids.inspect}"
    end

    test "a move between folders reports siblings from both the old and new parent" do
      move(node_for(@first), @other_folder, 0)

      ids = updated_ids
      assert_includes ids, node_for(@second).id,
                      "a sibling left behind in the previous parent still needs its " +
                      "position updated"
      assert_includes ids, node_for(@first).id,
                      "and so does the node that moved"

      duplicates = ids.select { |id| ids.count(id) > 1 }.uniq
      assert_empty duplicates, "still no duplicates across the two parents"
    end
  end
end
