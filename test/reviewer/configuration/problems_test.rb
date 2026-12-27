# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Configuration
    # A mistake in the file is explained with its line and something that works
    class ProblemsTest < Minitest::Test
      # The settings after `lint:`, then the line and message for each problem
      MESSAGES = {
        'env: [STRICT=1]' => [2, "`env` for 'lint' is a list, but has to be names and values. For example: `env: {rails_env: test}`"],
        'env: CI' => [2, "`env` for 'lint' is text, but has to be names and values. For example: `env: {rails_env: test}`"],
        'env: {a: [b]}' => [2, "`env` for 'lint' has to be names with one value each. For example: `env: {rails_env: test}`"],
        "tags: [x]\n  flags: 3" => [3, "`flags` for 'lint' is a number, but has to be names and values, or a list. For example: `flags: {format: json}`"],
        "files:\n    flag: ''\n    pattern: [a]" => [4, "`files.pattern` for 'lint' is a list, but has to be text. For example: `pattern: '*.rb'`"],
        'required:' => [2, "`required` for 'lint' is blank, but has to be true or false. For example: `required: true`"]
      }.freeze

      REVIEWS = {
        "lint:\n  name: Lint\n" => [1, "'lint' needs a `review` command. For example: `commands: {review: rubocop}`"],
        "lint:\n  review: x\n" => [2, "`review` for 'lint' has to be under `commands`. For example: `commands: {review: rubocop}`"],
        "lint:\n  commands:\n    reviw: x\n" => [3, "'lint' needs a `review` command, but has `reviw`. Did you mean `review`?"],
        "lint:\n  commands: rubocop\n" => [2, "`commands` for 'lint' is text, but has to be names and commands. For example: `commands: {review: rubocop}`"],
        "lint: rubocop\n" => [1, "'lint' is text, but has to be settings. For example: `commands: {review: rubocop}`"],
        '' => [nil, 'There are no tools in the file. For example: `rubocop: {commands: {review: rubocop}}`'],
        "- lint\n" => [nil, 'This is a list, not tools by name. For example: `rubocop: {commands: {review: rubocop}}`'],
        "a: &a\n  commands: {review: x}\nb: *a\n" => [nil, "YAML aliases, such as `*defaults`, aren't supported. Write the settings out for each tool"],
        "lint:\n  description: 2026-12-27\n" => [nil, 'A value is read as a date, not as text. Put it in quotes'],
        "lint:\n  tags: :a\n" => [nil, 'A value is read as a symbol, not as text. Put it in quotes'],
        "lint:\n\tcommands: x\n" => [2, /valid YAML.*Indent with spaces, not tabs/],
        "lint:\n  commands:\n    review: echo a: b\n" => [3, /valid YAML.*Put a value that contains a colon and a space in quotes/]
      }.freeze

      def test_a_problem_says_what_to_write
        MESSAGES.each { |settings, expected| assert_problems [expected], tool(settings) }
        REVIEWS.each { |file, expected| assert_problems [expected], file }
      end

      def test_every_problem_is_reported_in_the_order_of_the_file
        problems = problems_in("#{tool("flags: x\n  env: x")}spec: x\n")

        places = problems.map { |problem| [problem.line, problem.tool, problem.setting] }

        assert_equal [[2, 'lint', 'flags'], [3, 'lint', 'env'], [6, 'spec', nil]], places
      end

      def test_a_setting_is_only_reported_once
        assert_equal 1, problems_in(tool('env: [{a: b}]')).size
      end

      def test_every_example_works
        Problems::RULES.each do |rule|
          example = YAML.safe_load(rule.example)
          group = rule.path.size > 1 ? { rule.path.first.to_s => example } : example
          settings = { 'commands' => { 'review' => 'x' } }.merge(group) { |_name, usual, added| usual.merge(added) }

          assert_empty problems_in({ 'lint' => settings }.to_yaml), rule.example
        end
      end

      # It can be private, and errors end up in CI logs
      def test_a_value_is_never_shown
        ['env: {key: !!float hunter2}', 'env: {key: !ruby/class hunter2}', 'env: {key: !!float false}', 'env: [KEY=hunter2]', 'env: hunter2', 'env: {key: [hunter2]}', 'flags: hunter2', 'tags: {a: hunter2}', 'required: hunter2'].each do |settings|
          problems = problems_in(tool(settings))

          refute_empty problems, settings
          refute_match(/hunter2/, problems.join, settings)
        end
      end

      def test_the_last_of_two_settings_is_the_one_with_a_line
        assert_equal [3], problems_in(tool("env: {a: b}\n  env: x")).map(&:line)
      end

      def test_a_merged_setting_has_the_line_that_is_used
        assert_equal [3], problems_in(tool("<<: {env: {a: b}}\n  env: x")).map(&:line)
        assert_equal [3], problems_in(tool("env: {a: b}\n  <<: {env: x}")).map(&:line)
      end

      def test_a_null_character_does_not_hide_other_problems
        problems = problems_in(tool("env: {TOKEN: \"a\\0b\"}\n  required: 3"))

        assert_equal ["Line 2: `env` for 'lint' has a null character", 'Line 3: `required`'], [problems[0].to_s, problems[1].to_s[0, 18]]
      end

      def test_a_name_that_is_not_text_has_its_own_line
        assert_equal [1], problems_in("1: {commands: {review: x}}\n'1': {commands: {review: x}}\n").map(&:line)
      end

      def test_names_stay_on_one_line
        assert_equal 'li nt', problems_in("\"li\\nn\\0t\": x\n").first.tool
        assert_includes problems_in("\"li\\nnt\": {}\n").first.message, "'li nt' needs a"
        assert_predicate problems_in("!!binary /w==: {}\n").first.to_h.to_json, :valid_encoding?
      end

      private

      def tool(settings) = "lint:\n  #{settings}\n  commands:\n    review: x\n"

      def assert_problems(expected, file)
        problems = problems_in(file)

        assert_equal expected.size, problems.size, file
        expected.zip(problems).each do |(line, message), problem|
          assert_equal [line], [problem.line], file
          assert_operator message, :===, problem.message, "#{file}#{problem.message}"
        end
      end

      def problems_in(text)
        Tempfile.create('reviewer.yml') do |file|
          file.write(text)
          file.close
          Loader.new(file: file.path)
          []
        rescue Loader::InvalidConfigurationError => e
          e.problems
        end
      end
    end
  end
end
