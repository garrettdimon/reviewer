# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # Output is often cut down to its end, so the last line always says how the run went and never
  # says more than the JSON for the same request
  class LastLineCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      ruby:
        name: Ruby
        commands:
          review: echo
          format: echo
        files:
          pattern: '*.rb'
      css:
        name: CSS
        commands:
          review: echo
        files:
          pattern: '*.css'
      whole:
        name: Whole
        commands:
          review: echo
          format: echo
      audit:
        name: Audit
        commands:
          review: echo
      absent:
        skip_in_batch: true
        name: Absent
        commands:
          install: gem install absent
          review: absent-command
      broken:
        skip_in_batch: true
        name: Broken
        commands:
          review: 'false'
      noisy:
        skip_in_batch: true
        name: Noisy
        commands:
          review: seq 30; false
      manual:
        skip_in_batch: true
        tags: [slow]
        commands:
          review: echo
    YAML

    # The arguments for each ending, and its last line without the time
    ENDINGS = {
      %w[] => '✓ 4 tools passed',
      %w[ruby] => '✓ 1 tool passed',
      %w[-f a.rb] => '✓ 1 tool passed, 3 skipped',
      %w[whole -f a.rb] => '- No tools ran: 1 skipped',
      %w[absent] => '- No tools ran: 1 missing',
      %w[ruby absent] => '✓ 1 tool passed, 1 missing',
      %w[broken] => '✗ Broken failed',
      %w[ruby broken manual] => '✗ Broken failed, 1 tool passed, 1 not run',
      %w[noisy] => '✗ Noisy failed',
      %w[slow] => '- No tools ran. Matching tools run only when named: rvw manual',
      %w[failed] => '- No tools ran. No previous run found',
      %w[staged] => '- No tools ran. No reviewable staged files found',
      %w[rubby] => '✗ No tools ran. Unrecognized: rubby',
      %w[-f] => '✗ No tools ran. The --files option requires at least one file or path.',
      %w[branched] => "✗ No tools ran. Can't compare against origin/HEAD: origin/HEAD isn't set",
      %w[--bogus] => "✗ No tools ran. unknown option `--bogus'"
    }.freeze

    # Formats only differ once a tool is tried
    def test_every_ending_is_the_last_line_and_agrees_with_json
      each_ending do |arguments, expected|
        json = in_repository { |directory| rvw(directory, *arguments, '--json') }
        assert_equal expected_mark(json.json), expected[0], arguments.inspect

        formats = expected.include?('No tools ran.') ? [[]] : [[], %w[--format summary], %w[--raw]]
        formats.each { |format| assert_ending expected, json.exit_status, [*arguments, *format] }
      end
    end

    def test_a_suggested_command_escapes_a_key_with_a_space
      with_project("whole project:\n  commands:\n    review: 'true'\n", files: { 'a.rb' => '' }) do |directory|
        assert_match(/To run: rvw whole\\ project$/, rvw(directory, '-f', 'a.rb').stdout)
      end
    end

    def test_each_reason_takes_one_line_before_the_result
      expected = [
        'Skipped, no matching files: CSS',
        'Skipped, checks the whole project: Whole, Audit. To run: rvw whole audit',
        '✓ 1 tool passed, 3 skipped'
      ]

      in_repository do |directory|
        [[], %w[--format summary]].each do |format|
          run = rvw(directory, '-f', 'a.rb', *format)

          assert_equal expected, without_time(run.stdout).lines(chomp: true).last(3)
        end
      end
    end

    def test_missing_and_stopped_tools_are_explained_before_the_result
      in_repository do |directory|
        run = rvw(directory, 'whole', 'absent', 'broken', 'manual')
        expected = ['1 not installed:', '  Absent                gem install absent']

        assert_empty expected - run.stdout.lines(chomp: true)
        assert_equal ['Not run, an earlier tool failed: Manual', '✗ Broken failed, 1 tool passed, 1 missing, 1 not run'],
                     without_time(run.stdout).lines(chomp: true).last(2)
      end
    end

    def test_formatting_never_suggests_the_whole_project
      in_repository do |directory|
        run = fmt(directory, '-f', 'a.rb')

        assert_match(/^Skipped, checks the whole project: Whole$/, run.stdout)
        assert_equal '✓ 1 tool passed, 1 skipped', without_time(run.last_line)
      end
    end

    def test_any_name_fits_on_the_last_line
      { "|\n    Two\n    lines" => 'Two lines', '2024' => '2024', '' => 'Bad' }.each do |name, shown|
        with_project("bad:\n  name: #{name}\n  commands:\n    review: exit 1\n") do |directory|
          assert_equal "✗ #{shown} failed", without_time(rvw(directory).last_line)
          assert_equal "✗ #{shown} failed", without_time(rvw(directory, '--format', 'summary').last_line)
        end
      end
    end

    def test_declining_setup_does_not_look_like_a_result
      with_project(nil) do |directory|
        run = rvw(directory)

        assert_equal 0, run.exit_status
        assert_equal '- No tools ran. There is no .reviewer.yml', run.last_line
      end
    end

    private

    def assert_ending(expected, exit_status, arguments)
      run = in_repository { |directory| rvw(directory, *arguments) }

      assert_equal [expected, exit_status], [without_time(run.last_line), run.exit_status], "#{arguments}\n#{run.stdout}"
      assert run.stdout.end_with?("\n"), 'The last line must be complete'
      refute_includes run.stdout, '✓' if expected.start_with?('-')
    end

    # Each ending gets its own project, so they can run at the same time
    def each_ending
      ENDINGS.each_slice(4) do |endings|
        endings.map { |arguments, expected| Thread.new { yield arguments, expected } }.each(&:join)
      end
    end

    def in_repository(&) = with_repository(CONFIG, files: { 'a.rb' => '' }, &)

    def expected_mark(report)
      return '✗' if report['state'] == 'error' || report['success'] == false

      report.dig('summary', 'passed').positive? ? '✓' : '-'
    end
  end
end
