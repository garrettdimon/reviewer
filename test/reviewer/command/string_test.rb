# frozen_string_literal: true

require 'test_helper'
require 'json'
require 'open3'

module Reviewer
  class Command
    class StringTest < Minitest::Test
      def setup
        @settings = build_tool(:enabled_tool).settings
      end

      def test_can_control_seed_via_string_replacement
        settings = build_tool(:dynamic_seed_tool).settings
        cmd = Command::String.new(:review, tool_settings: settings)
        assert_equal 'ls -c --seed $SEED', cmd.to_s
      end

      def test_install_command_generates_correct_string
        cmd = Command::String.new(:install, tool_settings: @settings)

        assert_equal "WITH_SPACES='with spaces' WORD=second INTEGER=1 BOOLEAN=true ls -a", cmd.to_s
      end

      def test_prepare_command_generates_correct_string
        cmd = Command::String.new(:prepare, tool_settings: @settings)

        assert_equal "WITH_SPACES='with spaces' WORD=second INTEGER=1 BOOLEAN=true ls -b", cmd.to_s
      end

      # Its command isn't about files, and could read them as something else, as with `yarn install a.js`
      def test_prepare_command_is_never_given_files
        settings = Tool::Settings.new(:js, config: { commands: { prepare: 'yarn install' }, files: {} })

        assert_equal 'yarn install', Command::String.new(:prepare, tool_settings: settings, files: ['a.js']).to_s
      end

      def test_review_command_generates_correct_string
        cmd = Command::String.new(:review, tool_settings: @settings)

        assert_equal "WITH_SPACES='with spaces' WORD=second INTEGER=1 BOOLEAN=true ls -c --third 'third flag' --fourth 'fourth flag'", cmd.to_s
      end

      def test_format_command_generates_correct_string
        cmd = Command::String.new(:format, tool_settings: @settings)

        assert_equal "WITH_SPACES='with spaces' WORD=second INTEGER=1 BOOLEAN=true ls -d", cmd.to_s
      end

      def test_appends_files_when_tool_supports_file_targeting
        settings = build_tool(:file_targeting_tool).settings
        files = %w[lib/foo.rb lib/bar.rb]
        cmd = Command::String.new(:review, tool_settings: settings, files: files)

        assert_equal 'rubocop lib/foo.rb lib/bar.rb', cmd.to_s
      end

      def test_appends_files_with_flag_and_custom_separator
        settings = build_tool(:file_targeting_with_flag_tool).settings
        files = %w[lib/foo.rb lib/bar.rb]
        cmd = Command::String.new(:review, tool_settings: settings, files: files)

        assert_equal 'custom-lint --files lib/foo.rb,lib/bar.rb', cmd.to_s
      end

      def test_preserves_shell_sensitive_file_arguments
        settings = build_tool(:shell_file_targeting_tool).settings
        files = ['lib/space name.rb', 'lib/a;printf INJECTED;.rb', 'lib/$HOME.rb', 'lib/trailing-space.rb ']
        command = Command::String.new(:review, tool_settings: settings, files: files)

        stdout, stderr, status = Open3.capture3(command.to_s)

        assert status.success?, stderr
        assert_equal files, JSON.parse(stdout)
      end

      def test_does_not_append_files_when_tool_lacks_file_support
        files = %w[lib/foo.rb lib/bar.rb]
        cmd = Command::String.new(:review, tool_settings: @settings, files: files)

        # Should not include files - enabled_tool has no files: config
        refute_includes cmd.to_s, 'lib/foo.rb'
      end

      def test_does_not_append_files_when_no_files_provided
        settings = build_tool(:file_targeting_tool).settings
        cmd = Command::String.new(:review, tool_settings: settings, files: [])

        assert_equal 'rubocop', cmd.to_s
      end

      def test_uses_file_scoped_command_when_files_present
        settings = build_tool(:file_scoped_command_tool).settings
        files = %w[test/models/user_test.rb test/models/post_test.rb]
        cmd = Command::String.new(:review, tool_settings: settings, files: files)

        assert_equal 'bundle exec ruby -Itest test/models/user_test.rb test/models/post_test.rb', cmd.to_s
      end

      def test_uses_standard_command_when_no_files_scoped
        settings = build_tool(:file_scoped_command_tool).settings
        cmd = Command::String.new(:review, tool_settings: settings, files: [])

        assert_equal 'bundle exec rake test', cmd.to_s
      end

      def test_uses_standard_command_when_no_file_scoped_override
        settings = build_tool(:file_targeting_tool).settings
        files = %w[lib/foo.rb lib/bar.rb]
        cmd = Command::String.new(:review, tool_settings: settings, files: files)

        # file_targeting_tool has no files.review override, uses normal command + files
        assert_equal 'rubocop lib/foo.rb lib/bar.rb', cmd.to_s
      end
    end
  end
end
