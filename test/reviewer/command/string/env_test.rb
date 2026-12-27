# frozen_string_literal: true

require 'test_helper'

module Reviewer
  module Commands
    class String
      class EnvTest < Minitest::Test
        def setup
          @env_pairs = {
            environment: 'production',
            verbose: true
          }
          @env = Reviewer::Command::String::Env.new(@env_pairs)
        end

        def test_casts_to_a_string
          env_string = 'ENVIRONMENT=production VERBOSE=true'
          assert_equal env_string, @env.to_s
        end

        def test_properly_format_nonstring_data_types
          assert_includes @env.to_a, 'ENVIRONMENT=production'
          assert_includes @env.to_a, 'VERBOSE=true'
        end

        def test_handles_values_with_spaces
          @env_pairs = {
            environment: 'production env'
          }
          @env = Reviewer::Command::String::Env.new(@env_pairs)
          env_string = "ENVIRONMENT='production env'"
          assert_equal env_string, @env.to_s
        end

        def test_a_shell_reads_a_value_with_spaces_and_apostrophes_as_it_was_written
          value = "say 'two words' now, it's $HOME"
          env = Reviewer::Command::String::Env.new({ opts: value })

          assert_equal ["OPTS=#{value}"], Shellwords.split(env.to_s)
        end

        def test_a_value_with_shell_operators_is_kept_whole
          ['/save|load$/', 'a;b', 'a&b', 'a>b', 'a(b)', "a\tb", '#slow', '/\d+|total/', '\(a|b\)', '${A}|b'].each do |value|
            env = Reviewer::Command::String::Env.new({ opts: value })

            assert_equal "OPTS='#{value}'", env.to_s
          end
        end

        def test_a_value_with_an_unclosed_quote_is_kept_whole
          ["it's", 'a"b', "it's|b"].each do |value|
            env = Reviewer::Command::String::Env.new({ opts: value })

            assert_equal ["OPTS=#{value}"], Shellwords.split(env.to_s)
          end
        end

        def test_a_value_that_uses_shell_syntax_is_left_alone
          ['$HOME', '~/reports', '*.rb', "'a|b'", '"a|b"', 'a\|b', '$(date;id)', %q('a\'), '$((1<2))', "${A:-'}'}", '$(id;")")', "$'it\\'s'", %q("${A:-"it's"}")].each do |value|
            env = Reviewer::Command::String::Env.new({ opts: value })

            assert_equal "OPTS=#{value}", env.to_s
          end
        end

        def test_excludes_unset_env_variables
          @env_pairs = {
            environment: 'production',
            verbose: nil
          }
          @env = Reviewer::Command::String::Env.new(@env_pairs)
          env_string = 'ENVIRONMENT=production'
          assert_equal env_string, @env.to_s
        end
      end
    end
  end
end
