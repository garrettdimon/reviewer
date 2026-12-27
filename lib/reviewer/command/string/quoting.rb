# frozen_string_literal: true

module Reviewer
  class Command
    class String
      # Keeps a setting's value together when a shell would otherwise split it, or read part of it as
      # another command. Other values are left as they are, so one can still use the shell's own syntax.
      module Quoting
        # What a shell already keeps together: an escaped character, quotes, or a variable
        KEPT_TOGETHER = /\\.|\$'(?:\\.|[^'\\])*+'|'[^']*'|"(?:\\.|[^"\\])*+"|\$\{\w+\}/m

        # What ends a word in a shell, or takes in whatever comes next
        BREAKS_WORD = /[|&;<>()\t\n'"\\]/

        # A variable or command that a shell replaces, which quotes would turn into plain text
        REPLACED = /`|\$[\w{(]/

        # A command substitution, or an expansion with more than a name. These have rules of their own and
        # were written for a shell, so the whole value is left to it.
        SHELL_EXPANSION = /`|\$\(|\$\{(?!\w+\})/

        private

        def needs_quotes?(value)
          return false unless value.is_a?(::String)

          value.include?(' ') || breaks_word?(value) || loses_backslash?(value)
        end

        # Whether a shell would drop a backslash that escapes nothing, as in `/test_\d+/`
        def loses_backslash?(text)
          !text.match?(REPLACED) && text.scan(KEPT_TOGETHER).any?(/\A\\[a-z\d]/i)
        end

        # Whether anything other than a space would split the text
        def breaks_word?(text)
          !text.match?(SHELL_EXPANSION) && text.strip.gsub(KEPT_TOGETHER, '_').match?(BREAKS_WORD)
        end

        # Ends the quotes for each apostrophe, since a shell has no other way to keep one inside them
        def quote(text) = "'#{text.gsub("'") { "'\\''" }}'"
      end
    end
  end
end
