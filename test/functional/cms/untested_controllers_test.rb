require 'test_helper'

module Cms
  # CHARACTERIZATION: ToolbarController is dead code. It is routed, but its template and
  # layout don't exist, so these tests stop at the render error.
  class ToolbarControllerTest < ActionController::TestCase
    tests Cms::ToolbarController

    include Cms::ControllerTestHelper

    def setup
      given_a_site_exists
      login_as_cms_admin
      @page = create(:page, section: root_section, name: "Toolbar Page")
    end

    MISSING_TEMPLATE_ERRORS = [ActionView::MissingTemplate, ActionController::UnknownFormat].freeze

    def get_index(params = {})
      get :index, params: params
      flunk "GET /toolbar rendered successfully -- the controller may have been revived"
    rescue *MISSING_TEMPLATE_ERRORS
      # expected: the template doesn't exist
    end

    test "index enables the page toolbar by default" do
      get_index
      assert assigns(:page_toolbar_enabled),
             "the toolbar should be enabled unless page_toolbar is explicitly '0'"
    end

    test "index disables the page toolbar when asked" do
      get_index(page_toolbar: "0")
      refute assigns(:page_toolbar_enabled),
             "page_toolbar=0 is the one value that turns the toolbar off"
    end

    test "index loads the requested version of the page" do
      get_index(page_id: @page.id, page_version: @page.draft.version)
      assert_equal @page.id, assigns(:page).id
    end

    test "index tolerates a blank page_id rather than raising" do
      get_index(page_id: "")
      assert_nil assigns(:page),
                 "a blank page_id must be treated as absent, not passed to Page.find"
    end
  end

  class PortletControllerTest < ActionController::TestCase
    tests Cms::PortletController

    include Cms::ControllerTestHelper

    def setup
      given_a_site_exists
      login_as_cms_admin
      @portlet = DynamicPortlet.create!(name: "Handler Portlet")
    end

    test "execute_handler refuses a method inherited from the portlet superclass" do
      # Without the guard, POST /portlet/:id/destroy would delete the portlet.
      assert Cms::Portlet.method_defined?('destroy'), "precondition"

      post :execute_handler, params: {id: @portlet.id, handler: 'destroy'}

      assert_response :forbidden
      assert Cms::Portlet.exists?(@portlet.id), "the portlet must still be there"
    end

    test "execute_handler refuses a private method" do
      # Kernel#puts stands in for any private method.
      assert DynamicPortlet.private_method_defined?('puts'), "precondition"

      post :execute_handler, params: {id: @portlet.id, handler: 'puts'}

      assert_response :forbidden
    end
  end

  class PageComponentsControllerTest < ActionController::TestCase
    tests Cms::PageComponentsController

    include Cms::ControllerTestHelper

    def setup
      given_a_site_exists
      login_as_cms_admin
      @page = create(:page, section: root_section, name: "Original Title")
    end

    test "update saves the component and responds successfully" do
      put :update, params: {
        id: @page.id,
        content: {"page_title" => {"type" => "simple", "data" => {}, "value" => "New Title"}},
        format: :json
      }

      assert_response :success
      assert_equal "New Title", Cms::Page.find(@page.id).draft.title
    end

    test "new exposes the content types the editor can add" do
      get :new

      assert_response :success
      assert assigns(:content_types), "the add-content menu needs the connectable types"
      assert assigns(:default_type)
    end
  end
end
