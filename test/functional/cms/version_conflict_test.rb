require 'test_helper'

# The edit-conflict screen, reached the way a user reaches it.
module Cms
  class VersionConflictTest < ActionController::TestCase
    tests Cms::PagesController
    include Cms::ControllerTestHelper

    def setup
      given_there_is_a_cmsadmin
      given_there_is_a_sitemap
      login_as_cms_admin
      @admin = Cms::User.find_by_login('cmsadmin')

      @page = create(:page, section: root_section, name: "Contested Page")
      @page.name = "Version Two"
      @page.save!
      # The conflict partial renders updated_by.full_name, which the factory doesn't set.
      @page.update_column(:updated_by_id, @admin.id)
    end

    def lock_version_from_the_edit_form
      get :edit, params: {id: @page.id}
      assigns(:page).lock_version
    end

    # Editor B, who gets there first and wins.
    def another_editor_saves(name = "Their Edit")
      other = Cms::Page.find(@page.id).as_of_draft_version
      other.name = name
      # Assigning arms the stale check, like a real form post.
      other.lock_version = other.lock_version
      other.save!
      Cms::Page.where(id: @page.id).update_all(updated_by_id: @admin.id)
    end

    def update_with_stale_lock_version
      stale = lock_version_from_the_edit_form
      another_editor_saves
      put :update, params: {id: @page.id, page: {name: "My Edit", lock_version: stale}}
    end

    test "the edit-conflict screen renders" do
      update_with_stale_lock_version

      assert_response :success,
                      "the conflict screen must render. Before B.2 this raised " +
                      "ActionView::MissingTemplate for cms/shared/_version_conflict_error."
      assert_template "cms/pages/edit"
    end

    test "the conflict screen shows the other version's error partial" do
      update_with_stale_lock_version

      assert_select "#version-conflict.error", 1,
                    "_version_conflict_error.html.erb did not render"
      assert_select "#version-conflict", /Version Conflict/
      assert_select "#version-conflict", /#{@admin.full_name}/,
                    "the partial names the user who committed the other version"
    end

    test "the conflict screen shows the diff partial" do
      update_with_stale_lock_version

      assert_select "table#diff", 1,
                    "_version_conflict_diff.html.erb did not render. It was broken the " +
                    "same way and in the same file, and fixing only the error partial " +
                    "would have left this screen raising on the very next line."
      assert_select "table#diff td", /Their Edit/
    end

    # Resubmitting with the other version's lock_version wins next time instead of conflicting forever.
    test "the conflict form carries the other version's lock_version forward" do
      update_with_stale_lock_version

      other_version = Cms::Page.find(@page.id)
      assert_select "input#page_lock_version[value=?]", other_version.lock_version.to_s
    end

    test "the ordinary edit screen renders neither conflict partial" do
      get :edit, params: {id: @page.id}

      assert_response :success
      assert_nil assigns(:other_version)
      assert_select "#version-conflict", false,
                    "the conflict partial must render only in the conflict branch"
      assert_select "table#diff", false
    end

    # --- whether the conflict is real, not just whether the screen renders ---

    test "the losing edit does not overwrite the winning one" do
      update_with_stale_lock_version

      assert_equal "Their Edit", Cms::Page.find(@page.id).draft.name,
                   "the conflicting save must not have landed"
    end

    test "an ordinary edit with a current lock_version succeeds" do
      current = lock_version_from_the_edit_form

      put :update, params: {id: @page.id, page: {name: "Just Me", lock_version: current}}

      assert_redirected_to @page
      assert_equal "Just Me", Cms::Page.find(@page.id).draft.name
      assert_nil assigns(:other_version)
    end

    test "the edit form carries the content row's real lock_version" do
      db = Cms::Page.connection.select_value(
        "SELECT lock_version FROM cms_pages WHERE id = #{@page.id}").to_i
      assert_operator db, :>, 0, "precondition: the row has moved off the default"

      get :edit, params: {id: @page.id}

      # Message goes in options: after `?`, a bare String would be matched as the element's text.
      assert_select "input#page_lock_version[value=?]", db.to_s,
                    count: 1,
                    message: "the edit form must post back the row's real lock_version"
    end
  end

  # Content blocks reach the conflict screen through ContentBlockController, which has its own rescue.
  class BlockVersionConflictTest < ActionController::TestCase
    tests Cms::HtmlBlocksController
    include Cms::ControllerTestHelper

    def setup
      given_a_site_exists
      login_as_cms_admin
      @admin = Cms::User.find_by_login('cmsadmin')
      @block = create(:html_block, name: "Contested Block", content: "v1")
    end

    def update_with_stale_lock_version
      get :edit, params: {id: @block.id}
      stale = assigns(:block).lock_version

      Cms::User.current = @admin
      other = Cms::HtmlBlock.find(@block.id).as_of_draft_version
      other.content = "Their Edit"
      other.lock_version = other.lock_version
      other.save!
      Cms::HtmlBlock.where(id: @block.id).update_all(updated_by_id: @admin.id)

      put :update, params: {id: @block.id, html_block: {content: "My Edit", lock_version: stale}}
    end

    test "the block conflict screen shows the conflict box and not the generic error box" do
      update_with_stale_lock_version

      assert_response :success
      assert_select "#version-conflict", 1
      assert_select "#errorExplanation", false,
                    "a stale save is a conflict, not an error: only the Version Conflict box should show"
    end
  end
end
