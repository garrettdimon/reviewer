# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Tool
    class SettingsTest < Minitest::Test
      def setup
        @tool = :example
        @config = {
          commands: {
            review: 'example'
          }
        }
        @settings = Settings.new(@tool, config: @config)
      end

      def test_compares_settings_values_for_equality
        config_a = { name: 'Tool A', commands: { review: 'ls' } }
        config_b = { name: 'Tool B', commands: { review: 'ls -a' } }
        settings_one = Settings.new(:tool_a, config: config_a)
        settings_two = Settings.new(:tool_a, config: config_a)
        settings_three = Settings.new(:tool_b, config: config_b)
        assert settings_one == settings_two
        assert settings_one.eql?(settings_two)
        refute settings_one == settings_three
        refute settings_one.eql?(settings_three)
      end

      def test_uses_provided_config
        config = { name: 'Enabled Test Tool', commands: { review: 'ls' } }
        settings = Settings.new(:enabled_tool, config: config)
        assert_equal 'Enabled Test Tool', settings.name
      end

      def test_exposes_enabled_or_disbled_status_with_enabled_as_default
        assert @settings.enabled?
        refute @settings.disabled?

        @config[:disabled] = true
        @settings = Settings.new(@tool, config: @config)
        refute @settings.enabled?
        assert @settings.disabled?
      end

      def test_skip_in_batch_defaults_to_false
        refute @settings.skip_in_batch?
      end

      def test_skip_in_batch_reads_every_way_to_write_true_or_false
        { true => [true, 'true', 'yes', 'Yes', 'on', 'y', 1, '1'], false => [false, 'false', 'no', 'NO', 'off', 'n', 0, '0', nil, ''] }
          .each do |expected, values|
          values.each do |value|
            assert_equal expected, Settings.new(@tool, config: { skip_in_batch: value }).skip_in_batch?, value.inspect
          end
        end
      end

      def test_skip_in_batch_reads_new_key
        @config[:skip_in_batch] = true
        @settings = Settings.new(@tool, config: @config)
        assert @settings.skip_in_batch?
      end

      def test_skip_in_batch_falls_back_to_disabled_key
        @config[:disabled] = true
        @settings = Settings.new(@tool, config: @config)
        assert @settings.skip_in_batch?
      end

      def test_skip_in_batch_prefers_new_key_over_disabled
        @config[:skip_in_batch] = false
        @config[:disabled] = true
        @settings = Settings.new(@tool, config: @config)
        refute @settings.skip_in_batch?
      end

      def test_enabled_reflects_skip_in_batch
        @config[:skip_in_batch] = true
        @settings = Settings.new(@tool, config: @config)
        refute @settings.enabled?
        assert @settings.disabled?
      end

      def test_provides_the_tool_name_with_the_key_as_default
        assert_equal @tool, @settings.key
        assert_equal @tool.to_s.capitalize, @settings.name

        @config[:name] = 'Tool Name'
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:name], @settings.name
      end

      def test_provides_the_tool_description
        assert_equal "(No description provided for '#{@settings.name}')", @settings.description

        @config[:description] = 'description'
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:description], @settings.description
      end

      def test_provides_the_tool_tags_with_empty_array_as_default
        assert_equal([], @settings.tags)

        @config[:tags] = %w[ruby css]
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:tags], @settings.tags
      end

      def test_provides_the_tool_links_with_empty_hash_as_default
        assert_equal({}, @settings.links)

        @config[:links] = { home: 'https://example.com' }
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:links], @settings.links
      end

      def test_provides_the_tool_environment_variables_with_empty_hash_as_default
        assert_equal({}, @settings.env)

        @config[:env] = { frictionless: true }
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:env], @settings.env
      end

      def test_provides_the_tool_flags_with_empty_hash_as_default
        assert_equal({}, @settings.flags)

        @config[:flags] = {
          q: true,
          verbose: false
        }
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:flags], @settings.flags
      end

      def test_provides_the_tool_max_exit_status_with_zero_as_default
        assert_equal 0, @settings.max_exit_status

        @config[:commands] = {
          review: 'example review',
          max_exit_status: 3
        }
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config.dig(:commands, :max_exit_status), @settings.max_exit_status
      end

      def test_provides_the_tool_commands_with_empty_hash_as_default
        assert_equal @config[:commands], @settings.commands

        @config[:commands] = {
          install: 'example install',
          prepare: 'example prepare',
          review: 'example review'
        }
        @settings = Settings.new(@tool, config: @config)
        assert_equal @config[:commands], @settings.commands
      end

      def test_provides_file_targeting_config_with_defaults
        assert_equal '', @settings.files_flag
        assert_equal ' ', @settings.files_separator

        @config[:files] = { flag: '--files', separator: ',' }
        @settings = Settings.new(@tool, config: @config)
        assert_equal '--files', @settings.files_flag
        assert_equal ',', @settings.files_separator
      end

      def test_indicates_whether_tool_supports_file_targeting
        refute @settings.supports_files?

        @config[:files] = { flag: '', separator: ' ' }
        @settings = Settings.new(@tool, config: @config)
        assert @settings.supports_files?
      end

      def test_provides_file_pattern_with_nil_as_default
        assert_nil @settings.files_pattern

        @config[:files] = { flag: '', separator: ' ', pattern: '*.rb' }
        @settings = Settings.new(@tool, config: @config)
        assert_equal '*.rb', @settings.files_pattern
      end

      def test_provides_map_to_tests_with_nil_as_default
        assert_nil @settings.map_to_tests

        @config[:files] = { flag: '', separator: ' ', pattern: '*_test.rb', map_to_tests: 'minitest' }
        @settings = Settings.new(@tool, config: @config)
        assert_equal 'minitest', @settings.map_to_tests
      end

      def test_provides_files_command_with_nil_as_default
        assert_nil @settings.files_command(:review)
        assert_nil @settings.files_command(:format)
      end

      def test_provides_files_command_for_review
        @config[:files] = { review: 'bundle exec ruby -Itest', pattern: '*_test.rb' }
        @settings = Settings.new(@tool, config: @config)
        assert_equal 'bundle exec ruby -Itest', @settings.files_command(:review)
      end

      def test_provides_files_command_for_format
        @config[:files] = { format: 'bundle exec ruby -Itest --fix' }
        @settings = Settings.new(@tool, config: @config)
        assert_equal 'bundle exec ruby -Itest --fix', @settings.files_command(:format)
      end

      def test_files_command_returns_nil_for_unconfigured_type
        @config[:files] = { review: 'bundle exec ruby -Itest' }
        @settings = Settings.new(@tool, config: @config)
        assert_nil @settings.files_command(:format)
      end
    end
  end
end
