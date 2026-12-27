# frozen_string_literal: true

module Reviewer
  class Command
    class String
      # Keeps a setting's value together when a shell would otherwise split it, or read part of it as
      # another command. Other values are left as they are, so one can still use the shell's own syntax.
      module Quoting
        # What a shell already keeps together: an escaped character, quotes, or a variable
        KEPT_TOGETHER = /\\.|'[^']*'|"(?:\\.|[^"\\])*+"|\$\{\w+\}/m

        # What ends a word in a shell, starts a comment, or takes in whatever comes next
        BREAKS_WORD = /[|&;<>()\t\n'"\\]|\A#/

        # A command substitution, or an expansion with more than a name. These have rules of their own and
        # were written for a shell, so the whole value is left to it.
        SHELL_EXPANSION = /`|\$[('"]|\$\{(?!\w+\})/

        private

        def needs_quotes?(value)
          return false unless value.is_a?(::String)
          return true if value.include?(' ')

          !value.match?(SHELL_EXPANSION) && value.strip.gsub(KEPT_TOGETHER, '_').match?(BREAKS_WORD)
        end

        # Ends the quotes for each apostrophe, since a shell has no other way to keep one inside them
        def quote(text) = "'#{text.gsub("'") { "'\\''" }}'"
      end
    end
  end
end
