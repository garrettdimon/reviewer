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
        { pattern: ['*.rb', '*.js'], separator: 1, flag: ['--files'] }.each do |setting, value|
          Tempfile.create('reviewer.yml') do |file|
            file.write({ 'lint' => { 'commands' => { 'review' => 'x' }, 'files' => { setting.to_s => value } } }.to_yaml)
            file.close

            error = assert_raises(Loader::InvalidConfigurationError) { Loader.new(file: file.path) }
            assert_match(/'lint' has a 'files.#{setting}' setting that isn't text/, error.message)
          end
        end
      end

      # The first file would be run in place of a blank command
      def test_file_commands_must_be_commands
        { review: ' ', format: ['x'] }.each do |setting, value|
          Tempfile.create('reviewer.yml') do |file|
            file.write({ 'lint' => { 'commands' => { 'review' => 'x' }, 'files' => { setting.to_s => value } } }.to_yaml)
            file.close

            error = assert_raises(Loader::InvalidConfigurationError) { Loader.new(file: file.path) }
            assert_match(/'lint' has a 'files.#{setting}' setting that isn't a command/, error.message)
          end
        end
      end

      def test_other_settings_must_be_text
        {
          'commands.format' => { 'commands' => { 'format' => true } },
          'commands.prepare' => { 'commands' => { 'prepare' => ['x'] } },
          'commands.install' => { 'commands' => { 'install' => 1 } },
          'files.map_to_tests' => { 'files' => { 'map_to_tests' => true } },
          'summary.label' => { 'summary' => { 'pattern' => 'x', 'label' => 1 } }
        }.each do |setting, tool|
          Tempfile.create('reviewer.yml') do |file|
            file.write({ 'lint' => tool.merge('commands' => { 'review' => 'x', **tool.fetch('commands', {}) }) }.to_yaml)
            file.close

            error = assert_raises(Loader::InvalidConfigurationError, setting) { Loader.new(file: file.path) }
            assert_match(/'lint' has a '#{setting}' setting that isn't text/, error.message)
          end
        end
      end

      private

      def config_file = Reviewer.configuration.file
    end
  end
end
