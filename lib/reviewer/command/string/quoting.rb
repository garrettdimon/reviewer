# frozen_string_literal: true

module Reviewer
  class Command
    class String
      # Keeps a setting's value together when a shell would otherwise split it, or read part of it as
      # another command. Other values are left as they are, so one can still use the shell's own syntax.
      module Quoting
        # What ends a word in a shell, or starts a comment
        ENDS_WORD = /[|&;<>()\t\n]|\A#/

        # What shows that a value was written for a shell, with its own quotes or something to expand
        SHELL_SYNTAX = /['"\\`]|\$[\w{(]/

        private

        def needs_quotes?(value)
          return false unless value.is_a?(::String)

          text = value.strip
          value.include?(' ') || (text.match?(ENDS_WORD) && !text.match?(SHELL_SYNTAX))
        end

        # Ends the quotes for each apostrophe, since a shell has no other way to keep one inside them
        def quote(text) = "'#{text.gsub("'") { "'\\''" }}'"
      end
    end
  end
end
