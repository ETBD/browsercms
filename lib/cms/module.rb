require 'cms/engine_helper'

module Cms

  # All BrowserCMS modules will serve static assets from their public directory.
  module Module

    def self.current_namespace=(ns)
      @ns = ns
    end

    def self.current_namespace
      @ns
    end

    # This is a bit of a hack, but we need to store the current namespaces so that module developers can just write:
    #
    # BcmsZoo::Engine.routes.draw do
    #   <tt>content_blocks :bear</tt>
    # end
    #
    # And have it correctly find the right namespaced class model (i.e. BcmsZoo::Bear)
    def routes
      Module.current_namespace = ::Cms::EngineAware.module_name(self.class)
      super
    end
  end
end