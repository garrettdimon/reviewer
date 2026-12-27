# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Command
    class String
      class QuotingTest < Minitest::Test
        def test_a_value_with_shell_operators_is_kept_whole
          ['/save|load$/', 'a;b', 'a&b', 'a>b', 'a(b)', "a\tb", '/\d+|total/', '\(a|b\)', '${A}|b', '"^a$"|b'].each do |value|
            assert_built_with "'#{value}'", value
          end
        end

        def test_a_value_with_an_unclosed_quote_is_kept_whole
          ["it's", 'a"b', "it's|b"].each do |value|
            assert_equal ["OPTS=#{value}"], Shellwords.split(Env.new({ opts: value }).to_s)
            assert_equal ['--opts', value], Shellwords.split(Flags.new({ opts: value }).to_s)
          end
        end

        def test_a_value_that_uses_shell_syntax_is_left_alone
          ['$HOME', '~/reports', '*.rb', "'a|b'", '"a|b"', 'a\|b', '$(date;id)', %q('a\'), '$((1<2))', '`\`pwd\`/bin/version`', "${A:-'}'}", '$(id;")")', "$'it\\'s'", %q("${A:-"it's"}")].each do |value|
            assert_built_with value, value
          end
        end

        def test_line_breaks_around_a_value_are_dropped
          assert_built_with 'fast', "\t\r\nfast\r\n"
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
