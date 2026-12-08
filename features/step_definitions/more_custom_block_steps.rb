# Merge this into manage_content_block_steps after pulling this forward into 3.5.x

When /^I add content to the main area of the page$/ do
  visit
  click_on "add_new_content_main"
end

Given /^a product "([^"]*)" has been added to a page$/ do |name|
  @product = FactoryBot.create(:product, :name => name)
  page = FactoryBot.create(:public_page)
  page.add_content(@product)
  page.publish!
end

When /^I view that product$/ do
  visit cms_product_path(@product)
end

Given /^html with "([^"]*)" has been added to a page$/ do |body|
  @block = FactoryBot.create(:html_block, :content => body)
  page = FactoryBot.create(:public_page)
  page.add_content(@block)
  page.publish!
end

Then /^a new product should be created$/ do
  expect(Dummy::Product.count). to eq(1)
end

EXPECTED_PRODUCT_NAME = "About Us"

Given(/^a product with a slug "(.*?)" exists$/) do |slug|
  FactoryBot.create(:product, name: EXPECTED_PRODUCT_NAME, slug: slug)
  expect(Dummy::Product.with_slug(slug)).not_to eq(nil)
end

Given /^no product with a slug "([^"]*)" exists$/ do |slug|
  expect(Dummy::Product.with_slug(slug)).to eq(nil)
end
When /^I view products in the content library$/ do
  visit dummy_products_path
end

Then /^I should see that product's page$/ do
  should_be_successful
  should_see_a_page_titled EXPECTED_PRODUCT_NAME
end

Given(/^a product exists with two versions$/) do
  @product = FactoryBot.create(:product, name: "Version 1")
  @product.name = "Version 2"
  @product.save!
  expect(@product.versions.size).to eq(2)
end

Then(/^I should be able to see the version history for that product$/) do
  visit dummy_product_path(@product)
  click_on "Versions"
  should_see_a_page_titled "Versions: '#{@product.name}'"
end
