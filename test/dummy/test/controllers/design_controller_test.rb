require "test_helper"

class DesignControllerTest < ActionController::TestCase
  test "should get show" do
    get :show, params: {page: "dashboard"}
    assert_response :success
  end

end
