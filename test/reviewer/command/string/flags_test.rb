# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Command
    class String
      class FlagsTest < Minitest::Test
        def setup
          @flag_pairs = {
            f: true,
            n: nil,
            e: '',
            format: false,
            nil: nil,
            empty: ''
          }
          @flags = Reviewer::Command::String::Flags.new(@flag_pairs)
        end

        def test_casts_to_a_string
          flags_string = '-f true -n -e --format false --nil --empty'
          assert_equal flags_string, @flags.to_s
        end

        def test_a_shell_reads_a_value_with_spaces_and_apostrophes_as_it_was_written
          value = "say 'two words' now, it's $HOME"
          flags = Reviewer::Command::String::Flags.new({ name: value })

          assert_equal ['--name', value], Shellwords.split(flags.to_s)
        end

        def test_a_value_with_shell_operators_is_kept_whole
          ['/save|load$/', 'a;b', 'a&b', 'a>b', 'a(b)', "a\tb", '#slow', '/\d+|total/', '\(a|b\)', '${A}|b'].each do |value|
            flags = Reviewer::Command::String::Flags.new({ name: value })

            assert_equal "--name '#{value}'", flags.to_s
          end
        end

        def test_a_value_with_an_unclosed_quote_is_kept_whole
          ["it's", 'a"b', "it's|b"].each do |value|
            flags = Reviewer::Command::String::Flags.new({ name: value })

            assert_equal ['--name', value], Shellwords.split(flags.to_s)
          end
        end

        def test_a_value_that_uses_shell_syntax_is_left_alone
          ['$HOME', '~/reports', '*.rb', "'a|b'", '"a|b"', 'a\|b', '$(date;id)', %q('a\'), '$((1<2))', "${A:-'}'}", '$(id;")")', "$'it\\'s'", %q("${A:-"it's"}")].each do |value|
            flags = Reviewer::Command::String::Flags.new({ name: value })

            assert_equal "--name #{value}", flags.to_s
          end
        end

        def test_properly_format_single_letter_flags
          assert_includes @flags.to_a, '-f true'
          assert_includes @flags.to_a, '-n'
          assert_includes @flags.to_a, '-e'
        end

        def test_properly_format_multiple_letter_flags
          assert_includes @flags.to_a, '--format false'
          assert_includes @flags.to_a, '--empty'
          assert_includes @flags.to_a, '--nil'
        end
      end
    end
  end
end
