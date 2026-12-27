# frozen_string_literal: true

require_relative 'quoting'

module Reviewer
  class Command
    class String
      # Translates tool flag settings from the tool's configuration values into a single string or
      #   array that can be used to generate the command string
      class Flags
        include Quoting

        # An item in a list of flags is written as it would be in a command, such as `name=a` or `name a`
        LISTED_FLAG = /\A(?<name>[^\s=]+[\s=])(?<value>.+)\z/m

        attr_reader :flag_pairs

        # Creates an instance of command-string friendly flags
        # @param flag_pairs [Hash] the flags (keys) and their values
        #
        # @return [self]
        def initialize(flag_pairs)
          @flag_pairs = flag_pairs
        end

        # Creates a string-friendly format to use in a command
        #
        # @return [String] a string of flags that can be safely passed to a command
        def to_s
          to_a.join(' ')
        end

        # Creates an array of all flag name/value pairs
        #
        # @return [Array<String>] array of all flag strings to use to when running the command
        def to_a
          return flag_pairs.map { |key, value| flag(name(key), value) } if flag_pairs.is_a?(Hash)

          flag_pairs.map { |item, value| flag(listed(item), value) }
        end

        private

        def flag(key, value)
          dash = key.to_s.size == 1 ? '-' : '--'

          # YAML can add line breaks around a value, and a shell would end the command at one
          value = value.gsub(/\A[\t\n\v\f\r]+|[\t\n\v\f\r]+\z/, '') if value.is_a?(::String)
          value = quote(value) if needs_quotes?(value) || starts_comment?(value)

          "#{dash}#{key} #{value}".strip
        end

        def name(key) = breaks_word?(key.to_s) ? quote(key.to_s) : key

        # A space or tab in a listed item can separate two flags, as in `seed 13 --verbose`, so it isn't a
        # reason to add quotes. When the item starts with something that spans the space, as in `"name=a b"` or
        # `$(cat flags)`, it's treated as a whole.
        def listed(item)
          text = item.to_s.strip
          parts = LISTED_FLAG.match(text)
          if parts.nil? || parts[:name].match?(SHELL_EXPANSION) || breaks_word?(parts[:name])
            return breaks_item?(text) ? quote(text) : item
          end

          "#{parts[:name]}#{listed_value(parts[:value], after: parts[:name][-1])}"
        end

        # After `=`, a `#` is in the middle of a word. With a space, a value that would only lose a backslash is
        # left alone, since the quotes would take in the flags after it.
        def listed_value(value, after:)
          return quote(value) if breaks_item?(value) || (after != '=' && starts_comment?(value))

          !value.match?(/[ \t]/) && loses_backslash?(value) ? quote(value) : value
        end

        def breaks_item?(text) = breaks_word?(text.tr("\t", ' '))

        # A flag's value starts a word, where a shell reads `#` as a comment
        def starts_comment?(value) = value.to_s.start_with?('#')
      end
    end
  end
end
