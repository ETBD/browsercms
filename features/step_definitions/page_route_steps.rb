When /^create a Page Route with the following:$/ do |table|
  redirect = table.hashes.first
  select "/ (Home)", :from=>"Page"
  fill_in "Name", :with=>redirect['name']
  fill_in "Pattern", :with=>"/any/pattern"
  click_save_button
end

Given /^a Page Route exists$/ do
  @last_route = create(:page_route)
end
When /^I edit that page route$/ do
  visit "/cms/page_routes/#{@last_route.id}/edit"
end

Given /^a public page exists$/ do
  @last_page = create(:public_page)
end

When /^the page's template displays ":name" from the route$/ do
  use_template_for_last_page("Hello <%= @name %>")
end

When /^a page route with the pattern "([^"]*)" exists$/ do |pattern|
  @route = create(:page_route, :pattern=>pattern, :page=>@last_page, :code=>"@name = params[:name]")
end

Given /^there is a dynamic page that looks up content by date$/ do
  @last_page = create(:public_page)

  use_template_for_last_page("<%= @result %>")
end

def use_template_for_last_page(body)
  template = create(:page_template, :body => body)
  @last_page.update_attributes!(:template_file_name => "#{template.name}.html.erb")
  @last_page.publish!
end


When /^a page route with following exists:$/ do |table|
  data = table.hashes.first
  code = <<RUBY
if params[:year] == "2011"
  @result = "I worked"
else
  @result = "I didn't work"
end
RUBY
  @route = create(:page_route, :pattern=> data['pattern'], :code => code, :page=>@last_page)
  @route.add_constraint(:year, data['constraint']) if data['constraint']
  @route.via = data['method'] if data['method']
  @route.save!
end
Then /^I should see content for that year only$/ do
  expect(page.body).to include("I worked")
end

When /^I POST to (.+)$/ do |path|
  page.driver.post(path)
end
When /^I search for a path including "([^"]*)"$/ do |pattern|
  visit "/cms/routes?path=#{pattern}"
end
