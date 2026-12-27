# frozen_string_literal: true

module Reviewer
  class Command
    class String
      # Keeps a setting's value together when it has spaces. Other values are left as they are, so one
      # can still use the shell's own syntax.
      module Quoting
        private

        def needs_quotes?(value)
          value.is_a?(::String) && value.include?(' ')
        end

        # Ends the quotes for each apostrophe, since a shell has no other way to keep one inside them
        def quote(text) = "'#{text.gsub("'") { "'\\''" }}'"
      end
    end
  end
end
