# frozen_string_literal: true

require 'test_helper'

module Reviewer
  module Setup
    class CatalogTest < Minitest::Test
      NODE_COMMANDS = {
        eslint: { review: 'npx eslint .', format: 'npx eslint . --fix' },
        prettier: { review: 'npx prettier --check .', format: 'npx prettier --write .' },
        stylelint: {
          review: 'npx stylelint "**/*.css"',
          format: 'npx stylelint "**/*.css" --fix'
        },
        typescript: { review: 'npx tsc --noEmit' },
        biome: {
          review: 'npx @biomejs/biome check .',
          format: 'npx @biomejs/biome check . --fix'
        }
      }.freeze

      FILE_COMMANDS = {
        eslint: { file: 'a.js', review: 'npx eslint a.js', format: 'npx eslint --fix a.js' },
        stylelint: { file: 'a.css', review: 'npx stylelint a.css', format: 'npx stylelint --fix a.css' },
        biome: {
          file: 'a.js',
          review: 'npx @biomejs/biome check a.js',
          format: 'npx @biomejs/biome check --fix a.js'
        }
      }.freeze

      def test_all_returns_a_frozen_hash
        assert_kind_of Hash, Catalog.all
        assert Catalog.all.frozen?
      end

      def test_every_entry_has_a_review_command
        Catalog.all.each do |key, definition|
          commands = definition[:commands]
          assert commands.key?(:review), "#{key} is missing a :review command"
        end
      end

      def test_every_entry_has_detect_signals
        Catalog.all.each do |key, definition|
          detect = definition[:detect]
          assert_kind_of Hash, detect, "#{key} is missing :detect hash"

          has_signal = detect.key?(:gems) || detect.key?(:files) || detect.key?(:directories)
          assert has_signal, "#{key} has no detection signals (gems, files, or directories)"
        end
      end

      def test_every_entry_has_name_and_description
        Catalog.all.each do |key, definition|
          assert definition.key?(:name), "#{key} is missing :name"
          assert definition.key?(:description), "#{key} is missing :description"
        end
      end

      def test_includes_known_tools
        keys = Catalog.all.keys
        assert_includes keys, :bundle_audit
        assert_includes keys, :rubocop
        assert_includes keys, :reek
        assert_includes keys, :tests
        assert_includes keys, :specs
      end

      def test_config_for_returns_definition_without_detect
        config = Catalog.config_for(:rubocop)
        assert config.key?(:commands)
        refute config.key?(:detect)
      end

      def test_config_for_unknown_key_returns_nil
        assert_nil Catalog.config_for(:nonexistent_tool)
      end

      def test_detect_for_returns_detect_hash
        detect = Catalog.detect_for(:rubocop)
        assert_kind_of Hash, detect
        assert detect.key?(:gems) || detect.key?(:files)
      end

      def test_detect_for_unknown_key_returns_nil
        assert_nil Catalog.detect_for(:nonexistent_tool)
      end

      def test_tests_entry_has_file_configuration
        config = Catalog.config_for(:tests)
        assert_equal 'bundle exec rake test', config[:commands][:review]
        assert_equal '*_test.rb', config[:files][:pattern]
        assert_equal 'minitest', config[:files][:map_to_tests]
      end

      def test_node_tools_use_exact_commands
        actual = NODE_COMMANDS.keys.to_h do |key|
          [key, Catalog.config_for(key)[:commands]]
        end

        assert_equal NODE_COMMANDS, actual
      end

      # Naming the whole project as well as the file would change every other file
      def test_node_tools_given_a_file_leave_the_rest_of_the_project_alone
        FILE_COMMANDS.each do |key, expected|
          assert_equal expected.values_at(:review, :format), commands_for_file(key, expected[:file])
        end
      end

      private

      def commands_for_file(key, file)
        config = YAML.safe_load(ToolBlock.new(key, Catalog.config_for(key), js_runner: 'npx').to_s, symbolize_names: true)
        settings = Tool::Settings.new(key, config: config[key])
        %i[review format].map { |type| Command::String.new(type, tool_settings: settings, files: [file]).to_s }
      end
    end
  end
end
