# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Command
    class String
      # A tool is given each value in `env` and `flags` exactly as it was written, whatever characters it has. A real
      # shell reads the commands here, so nothing depends on how a value is quoted.
      class ShellReadingTest < Minitest::Test
        # Every character that isn't a letter or number, with some text that a shell would treat specially
        PIECES = [*(' '..'~').grep_v(/[a-z\d]/i), "\n", "\t", 'é', 'a', '7', '\d', '$HOME', '${HOME}', '$(echo no)', '`echo no`', '"a b"', "'a b'", '*.md', '--other'].freeze

        # Reviewer drops a line break at the end of a value, so none of these ends with one
        VALUES = PIECES.product(PIECES, ['', '7']).map(&:join).reject { |value| value.end_with?("\n") }.freeze

        def test_values_in_env
          assert_given(VALUES) { |value| ["#{Env.new({ name: value })}; printf '%s\\0' \"$NAME\"", [value]] }
        end

        def test_values_in_flags
          assert_given(VALUES) { |value| ["printf '%s\\0' #{Flags.new({ name: value })}", ['--name', value]] }
        end

        def test_items_in_a_list_of_flags
          assert_given(VALUES) { |value| ["printf '%s\\0' #{Flags.new(["name=#{value}", 'last'])}", ["--name=#{value}", '--last']] }
        end

        private

        # Every command runs in one shell, since starting one for each would take minutes
        def assert_given(values)
          commands, expected = values.map { |value| yield value }.transpose
          given = words_read_by_a_shell(commands)

          assert_empty commands.zip(expected, given).reject { |_, wanted, actual| wanted == actual }.first(3)
        end

        def words_read_by_a_shell(commands)
          output, = Open3.capture2e('sh', stdin_data: commands.map { |command| "#{command}\nprintf '\\1'\n" }.join)
          output.split("\1").map { |words| words.split("\0", -1)[..-2] }
        end
      end
    end
  end
end
