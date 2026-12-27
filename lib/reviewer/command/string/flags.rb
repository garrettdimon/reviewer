# frozen_string_literal: true

require_relative 'quoting'

module Reviewer
  class Command
    class String
      # Translates tool flag settings from the tool's configuration values into a single string or
      #   array that can be used to generate the command string
      class Flags
        include Quoting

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
          return flag_pairs.map { |name, value| flag(name, value) } if flag_pairs.is_a?(Hash)

          flag_pairs.map { |item| flag(item, nil) }
        end

        private

        # An empty value makes a switch, such as `--verbose`
        def flag(name, value)
          name = name.to_s.chomp
          value = value.to_s.chomp

          [quote("#{name.size == 1 ? '-' : '--'}#{name}"), (quote(value) unless value.empty?)].compact.join(' ')
        end
      end
    end
  end
end
