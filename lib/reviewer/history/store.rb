# frozen_string_literal: true

require 'yaml/store'

module Reviewer
  class History
    # Loads only the plain values Reviewer saves. Ruby 3.2 and 3.3 would otherwise create any object the
    # file describes, or raise an error of any kind.
    class Store < YAML::Store
      def load(content) = YAML.safe_load(content, permitted_classes: [Symbol]) || {}
    end
  end
end
