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

        def test_each_listed_item_is_one_flag
          { 'color' => '--color', 'q' => '-q', 'name=a' => '--name=a', "color\n" => '--color', 'name=a b' => "'--name=a b'",
            'seed 13' => "'--seed 13'", 'name="a"' => "'--name=\"a\"'" }.each do |item, flag|
            assert_equal flag, Reviewer::Command::String::Flags.new([item]).to_s
          end
        end

        def test_a_flag_without_a_value_is_one_word
          assert_equal "'--a|cat'", Reviewer::Command::String::Flags.new({ 'a|cat': nil }).to_s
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
