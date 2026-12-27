# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Configuration
    class LoaderTest < Minitest::Test
      def test_reads_the_yaml_configuration_file
        loader = Loader.new(file: config_file)
        assert loader.configuration.is_a? Hash
      end

      def test_provides_class_method_for_loading_configuration
        loader = Loader.configuration(file: config_file)
        assert loader.is_a? Hash
      end

      def test_hashes_configuration_with_symbol_keys
        loader = Loader.new(file: config_file)
        assert loader.configuration.key?(:enabled_tool)
        refute loader.configuration.key?('enabled_tool')
      end

      def test_to_h
        loader_hash = Loader.new(file: config_file).to_h
        assert loader_hash.is_a? Hash
        assert loader_hash.key? :enabled_tool
      end

      def test_fails_gracefully_when_configuration_yaml_missing
        assert_raises(Loader::MissingConfigurationError) { Loader.new(file: 'test/fixtures/files/missing.yml') }
      end

      def test_fails_gracefully_with_malformed_configuration_yaml
        assert_raises(Loader::InvalidConfigurationError) { Loader.new(file: 'test/fixtures/files/test_commands_broken.yml') }
      end

      def test_fails_gracefully_with_empty_configuration_yaml
        assert_raises(Loader::InvalidConfigurationError) { Loader.new(file: 'test/fixtures/files/empty.yml') }
      end

      def test_fails_gracefully_when_commands_are_not_a_mapping
        assert_raises(Loader::InvalidConfigurationError) do
          Loader.new(file: 'test/fixtures/files/test_commands_invalid_shape.yml')
        end
      end

      def test_review_commands_present_returns_true_for_valid_config
        loader = Loader.new(file: config_file)
        assert loader.review_commands_present?
      end

      def test_raises_error_without_command_for_review
        assert_raises(Loader::MissingReviewCommandError) { Loader.new(file: 'test/fixtures/files/test_commands_no_review_command.yaml') }
      end

      def test_file_settings_must_be_text
        { pattern: ['*.rb', '*.js'], separator: 1, flag: ['--files'], map_to_tests: true }.each do |setting, value|
          assert_invalid_setting "files.#{setting}", 'text', 'files' => { setting.to_s => value }
        end
      end

      def test_other_commands_must_be_text
        { format: true, prepare: ['x'], install: 1 }.each do |setting, value|
          assert_invalid_setting "commands.#{setting}", 'text', 'commands' => { setting.to_s => value }
        end
      end

      # A list under `env` would be ignored, and the tool could pass without a variable it needs
      def test_env_and_flags_say_what_they_accept
        ['CI', ['STRICT=1'], []].each { |value| assert_invalid_setting 'env', 'a mapping', 'env' => value }
        assert_invalid_setting 'env', 'a mapping of single values', 'env' => { 'only' => %w[a b] }
        assert_invalid_setting 'env', 'a mapping of variable names, such as `rails_env`,', 'env' => { 'my-option' => 'x' }
        assert_invalid_setting 'flags', 'a mapping or a list', 'flags' => 'verbose'
        assert_invalid_setting 'flags', 'a mapping or a list of single values', 'flags' => { 'only' => %w[a b] }
      end

      # The first file would be run in place of a blank command
      def test_file_commands_must_be_commands
        { review: ' ', format: ['x'] }.each do |setting, value|
          assert_invalid_setting "files.#{setting}", 'a command', 'files' => { setting.to_s => value }
        end
      end

      private

      def config_file = Reviewer.configuration.file

      def assert_invalid_setting(setting, expected, tool)
        Tempfile.create('reviewer.yml') do |file|
          file.write({ 'lint' => { **tool, 'commands' => { 'review' => 'x', **tool.fetch('commands', {}) } } }.to_yaml)
          file.close

          error = assert_raises(Loader::InvalidConfigurationError, setting) { Loader.new(file: file.path) }
          assert_includes error.message, "The '#{setting}' setting for 'lint' isn't #{expected} in"
        end
      end
    end
  end
end
