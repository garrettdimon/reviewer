# frozen_string_literal: true

require 'test_helper'
require_relative '../support/quick_cli'

module Reviewer
  # A setting that's ignored is pointed out however a run ends, without changing how it ends
  class ConfigurationWarningsCLITest < Minitest::Test
    include QuickCLI

    MISSPELLED = "lint:\n  require: true\n  commands: {review: '%s'}\n"
    WARNING = ".reviewer.yml line 2: `require` for 'lint' isn't a setting, so it's ignored. Did you mean `required`?"

    ENDINGS = {
      'passes' => ['true', [], 0], 'fails' => ['false', [], 1], 'missing' => ['absent-tool', [], 0],
      'summary format' => ['true', %w[--format summary], 0], 'raw' => ['true', %w[--raw], 0],
      'nothing to retry' => ['true', %w[failed], 0], 'unknown tag' => ['true', %w[-t absent], 2], 'not a file' => ['true', %w[-f a.rb], 0], 'unknown name' => ['true', %w[absent], 2]
    }.freeze

    def test_text_warns_just_before_the_result
      each_ending do |name, run, exit_status|
        assert_equal exit_status, run.exit_status, name
        assert_equal WARNING, run.stdout.lines.map(&:chomp).reject(&:empty?)[-2], name
        assert_match(/\A[✓✗-] /, run.stdout.lines.last, name)
      end
    end

    def test_json_lists_the_warnings
      each_ending('--json') do |name, run, exit_status|
        assert_equal exit_status, run.exit_status, name
        assert_equal [[2, 'lint', 'require']], run.json['warnings'].map { |warning| warning.values_at('line', 'tool', 'setting') }, name
      end
    end

    def test_json_has_no_field_without_a_warning
      with_project("lint:\n  commands: {review: 'true'}\n") { |directory| refute_includes rvw(directory, '--json').json, 'warnings' }
    end

    def test_doctor_and_capabilities_show_the_warnings
      with_project(format(MISSPELLED, 'true')) do |directory|
        doctor = rvw(directory, 'doctor')

        assert_equal 0, doctor.exit_status
        assert_match(/Line 2: `require` for 'lint'/, doctor.stdout)
        assert_equal(['require'], rvw(directory, '--capabilities').json['warnings'].map { |warning| warning['setting'] })
      end
    end

    # The file isn't read for a request that's already refused, so its own problems don't hide the reason
    def test_a_refused_request_does_not_read_the_file
      with_project('lint: x') { |directory| assert_equal 'missing_files', rvw(directory, '-f', '--json').json.dig('error', 'code') }
    end

    private

    def each_ending(*options)
      ENDINGS.each do |name, (command, arguments, exit_status)|
        with_project(format(MISSPELLED, command)) { |directory| yield name, rvw(directory, *arguments, *options), exit_status }
      end
    end
  end
end
