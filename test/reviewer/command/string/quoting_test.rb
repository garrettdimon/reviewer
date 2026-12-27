# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Command
    class String
      # How a value looks in the command. `ShellReadingTest` checks that a shell gives the tool the same value.
      class QuotingTest < Minitest::Test
        def test_plain_text_is_not_quoted
          ['json', '13', 'lib/a-b_c.rb', 'a,b', 'user@example.com', 'a:b+c=d%', '$SEED', '--seed=$SEED'].each do |value|
            assert_built_with value, value
          end
        end

        def test_text_that_a_shell_would_change_is_quoted
          ['a b', 'a|b', '/\d+/', '$HOME', '$SEEDY|', '~/reports', '*.rb', '"a"', '#slow', 'é'].each do |value|
            assert_built_with "'#{value}'", value
          end
        end

        def test_an_apostrophe_ends_the_quotes_and_starts_them_again
          assert_built_with "'it'\\''s'", "it's"
        end

        def test_a_line_break_at_the_end_of_a_value_is_dropped
          assert_built_with "'a|b'", "a|b\n"
        end

        private

        def assert_built_with(expected, value)
          assert_equal "OPTS=#{expected}", Env.new({ opts: value }).to_s
          assert_equal "--opts #{expected}", Flags.new({ opts: value }).to_s
        end
      end
    end
  end
end
