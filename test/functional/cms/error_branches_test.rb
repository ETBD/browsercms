require 'test_helper'

module Cms
  class NotVersionedVersionsBranchTest < ActionController::TestCase
    tests Cms::CategoriesController
    include Cms::ControllerTestHelper

    def setup
      given_a_site_exists
      login_as_cms_admin
      @category_type = create(:category_type, name: "Colours")
      @category = create(:category, category_type: @category_type, name: "Blue")
    end

    test "versions answers Not Implemented for a content type that is not versioned" do
      refute Cms::Category.versioned?, "precondition: this is the branch under test"

      get :versions, params: {id: @category.id}

      assert_response :not_implemented
      assert_equal "Not Implemented", response.body
      assert_equal "text/plain", response.content_type,
                   "`render text:` would answer text/html here. That form is removed " +
                   "at Rails 5.1, and this assertion is what proves the conversion " +
                   "Phase 3 made actually took."
    end

    test "versions loads normally for a content type that is versioned" do
      assert Cms::HtmlBlock.versioned?, "precondition"

      block = Cms::HtmlBlock.create!(name: "Versioned", content: "x")
      @controller = Cms::HtmlBlocksController.new
      get :versions, params: {id: block.id}

      assert_response :success
      refute_equal "Not Implemented", response.body
    end
  end

end
