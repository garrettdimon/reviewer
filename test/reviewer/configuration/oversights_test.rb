# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Configuration
    # What Reviewer ignores in the file is pointed out, and nothing else is
    class OversightsTest < Minitest::Test
      IGNORED = "isn't a setting, so it's ignored"
      WARNINGS = {
        'require: true' => "`require` for 'lint' #{IGNORED}. Did you mean `required`?",
        'enviroment: {a: b}' => "`enviroment` for 'lint' #{IGNORED}. Did you mean `env`?",
        'flag: {a: b}' => "`flag` for 'lint' #{IGNORED}. Did you mean `flags`?",
        'disable: true' => "`disable` for 'lint' #{IGNORED}. Did you mean `skip_in_batch`?",
        'files: {patern: x}' => "`files.patern` for 'lint' #{IGNORED}. Did you mean `pattern`?",
        'files: {required: true}' => "`files.required` for 'lint' #{IGNORED}. It goes directly under 'lint'",
        'pattern: x' => "`pattern` for 'lint' #{IGNORED}. It goes under `files` or under `summary`",
        'max_exit_status: 1' => "`max_exit_status` for 'lint' #{IGNORED}. It goes under `commands`",
        'notes: x' => "`notes` for 'lint' #{IGNORED}",
        'files: {map_to_tests: jest}' => "`files.map_to_tests` for 'lint' isn't one Reviewer knows, so it's ignored. Use `minitest` or `rspec`",
        "summary: {pattern: '('}" => "`summary.pattern` for 'lint' isn't a valid regular expression, so it's ignored"
      }.freeze

      NOTHING_IGNORED = [
        'env: {environment: x, patern: y}', 'flags: {require: x}', 'flags: [require]', 'links: {usage: x}', 'disabled: true',
        'files: {map_to_tests: }', 'files: {map_to_tests: false}', 'files: {map_to_tests: rspec}', 'summary: {pattern: 3}', 'env: false',
        "<<: {env: {a: b}}\n  env: {a: c}"
      ].freeze

      def test_each_ignored_setting_has_a_line_and_a_suggestion
        WARNINGS.each { |setting, message| assert_equal [[3, message]], warnings_in(tool(setting)), setting }
      end

      def test_a_correct_file_has_no_warnings
        NOTHING_IGNORED.each { |setting| assert_empty warnings_in(tool(setting)), setting }
        assert_empty warnings_in(File.read('.reviewer.example.yml'))
        assert_empty warnings_in(File.read('.reviewer.yml'))
      end

      def test_generated_settings_have_no_warnings
        assert_empty warnings_in(Setup::Generator.new(Setup::Catalog.all.keys).generate)
      end

      # The example lists every setting except `disabled`, the older name for `skip_in_batch`
      def test_every_documented_setting_is_known
        example = YAML.safe_load_file('.reviewer.example.yml', symbolize_names: true).fetch(:'tool-name-key')

        Oversights::SETTINGS.each do |group, known|
          assert_equal (group ? example[group].keys : [*example.keys, :disabled]).sort, known.sort
        end
      end

      def test_a_repeated_name_says_which_one_is_used
        twice = 'is in the file more than once. Only this one is used'

        assert_equal [[4, "'lint' #{twice}"]], warnings_in("#{tool('name: a')}#{tool('name: b').sub("  commands:\n    review: x\n", "  commands: {review: x}\n")}")
        assert_equal [[4, "`env` for 'lint' #{twice}"]], warnings_in(tool("env: {a: b}\n  env: {a: c}"))
        assert_equal [[5, "`env.a` for 'lint' #{twice}"]], warnings_in(tool("env:\n    a: b\n    a: c"))
      end

      private

      def tool(setting) = "lint:\n  commands: {review: x}\n  #{setting}\n"

      def warnings_in(text)
        Tempfile.create('reviewer.yml') do |file|
          file.write(text)
          file.close
          Loader.new(file: file.path).warnings.map { |warning| [warning.line, warning.message] }
        end
      end
    end
  end
end
