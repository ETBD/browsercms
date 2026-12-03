# Rewrite test methods to avoid need to repeat :use_route => :cms in EVERY functional test call
# See http://edgeguides.rubyonrails.org/engines.html#testing-an-engine for why this would be necessary.
#
# Takes Rails 5 kwargs; KeywordControllerArgs in test_helper.rb adapts them for 4.2.
# use_route only works on 4.2 (5.0 passes it through as a param). @routes = Cms::Engine.routes
# is not a drop-in replacement: the dummy app's own controllers stop resolving.
module EngineControllerHacks
  %w(get post put patch delete head).each do |verb|
    define_method(verb) do |action, **kwargs|
      super(action, **with_engine_route(kwargs))
    end
  end

  private

  def with_engine_route(kwargs)
    params = (kwargs[:params] || {}).dup
    if params[:use_route] == false
      params.delete(:use_route)
    else
      params[:use_route] = :cms
    end
    kwargs.merge(params: params)
  end
end

ActionController::TestCase.send(:include, EngineControllerHacks)
