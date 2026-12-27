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

        def test_a_value_that_starts_like_a_comment_is_quoted
          assert_equal "--name '#slow'", Reviewer::Command::String::Flags.new({ name: '#slow' }).to_s
        end

        def test_a_listed_flag_keeps_how_it_was_written
          {
            'color' => '--color', 'q' => '-q', 'n 5' => '--n 5', 'seed 13' => '--seed 13', 'seed 13 --verbose' => '--seed 13 --verbose',
            'name=a' => '--name=a', 'name="a b"' => '--name="a b"', 'name="a|b" --verbose' => '--name="a|b" --verbose',
            'name=a\ b' => '--name=a\ b', 'name=#$TICKET' => '--name=#$TICKET',
            "format json\t--verbose" => "--format json\t--verbose", ' app/' => '-- app/', "\ncolor\n" => '--color',
            '$(cat flags)' => '--$(cat flags)', '`cat flags`' => '--`cat flags`'
          }.each { |item, flag| assert_equal flag, Reviewer::Command::String::Flags.new([item]).to_s }
        end

        def test_a_shell_reads_a_listed_value_as_it_was_written
          { 'name=a|cat' => ['--name=a|cat'], 'name a;b' => ['--name', 'a;b'], "name=it's" => ["--name=it's"],
            'name #slow' => ['--name', '#slow'], 'name /a b|c/' => ['--name', '/a b|c/'] }.each do |item, words|
            command = Reviewer::Command::String::Flags.new([item]).to_s

            assert_equal words.join("\n"), `printf '%s\n' #{command}`.chomp, item
          end
        end

        def test_a_listed_flag_can_have_quotes_around_all_of_it
          { '"name=a b"' => ['--name=a b'], "'name=a b'" => ['--name=a b'], '"name a #b"' => ['--name a #b'],
            "W'a b'" => ['--Wa b'], '"name=a b" --verbose' => ['--name=a b', '--verbose'] }.each do |item, words|
            flags = Reviewer::Command::String::Flags.new([item]).to_s

            assert_equal "--#{item}", flags
            assert_equal words, Shellwords.split(flags)
          end
        end

        def test_spaces_around_a_listed_flag_are_not_quoted
          { ' name=a|b ' => "--name='a|b'", ' a|cat ' => "--'a|cat'" }.each do |item, flag|
            assert_equal flag, Reviewer::Command::String::Flags.new([item]).to_s
          end
        end

        def test_a_flag_without_a_value_is_one_word
          ['a|cat', 'a;true', 'a|cat b', 'a;b=c', "it's"].each do |item|
            assert_equal ["--#{item}"], Shellwords.split(Reviewer::Command::String::Flags.new([item]).to_s)
          end
          assert_equal "--'a|cat'", Reviewer::Command::String::Flags.new({ 'a|cat': nil }).to_s
        end

        def test_a_backslash_is_kept_when_another_flag_follows
          { 'name=/test_\d+/ --verbose' => ['--name=/test_\d+/', '--verbose'], "name=/\\w\\D/\t--verbose" => ['--name=/\w\D/', '--verbose'],
            'name /\d/ --only "\d b" a\ b' => ['--name', '/\d/', '--only', '\d b', 'a b'] }.each do |item, words|
            command = Reviewer::Command::String::Flags.new([item]).to_s

            assert_equal words.join("\n"), `printf '%s\n' #{command}`.chomp, item
          end
          assert_equal '--name=$SUITE\test --verbose', Reviewer::Command::String::Flags.new(['name=$SUITE\test --verbose']).to_s
        end

        def test_a_listed_value_keeps_a_backslash_that_escapes_nothing
          assert_equal "--name='/test_\\d+/'", Reviewer::Command::String::Flags.new(['name=/test_\d+/']).to_s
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
