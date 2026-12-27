# frozen_string_literal: true

require 'shellwords'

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

        # An expansion that can hold quotes of its own
        NESTS_QUOTES = /\$['"({]|`/

        private

        def needs_quotes?(value)
          return false unless value.is_a?(::String)

          text = value.strip
          value.include?(' ') || (text.match?(ENDS_WORD) && !text.match?(SHELL_SYNTAX)) || unclosed_quote?(text)
        end

        # Such as the apostrophe in "it's", which would take in everything up to the next one. Quotes can nest
        # inside an expansion in ways Shellwords can't read, so a value with one is left to the shell.
        def unclosed_quote?(text)
          return false if text.match?(NESTS_QUOTES)

          Shellwords.split(text)
          false
        rescue ArgumentError
          true
        end

        # Ends the quotes for each apostrophe, since a shell has no other way to keep one inside them
        def quote(text) = "'#{text.gsub("'") { "'\\''" }}'"
      end
    end
  end
end
