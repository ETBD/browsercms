# Required by bin/bcms (looks unused from app/ and lib/); every bcms command calls generate_devise_configuration.

# For devise.rb.erb, which calls SecureRandom.hex.
require 'securerandom'

module Cms
  module Commands
    module ToVersion400

      def generate_devise_configuration
        template 'devise.rb.erb', 'config/initializers/devise.rb'
      end
    end
  end
end
