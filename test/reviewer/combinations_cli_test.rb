# frozen_string_literal: true

require 'test_helper'
require_relative '../support/forked_cli'

module Reviewer
  # Bugs in Reviewer have mostly been combinations that no single example covered. These try every combination of a
  # few parts, and check what has to be true for all of them.
  class CombinationsCLITest < Minitest::Test
    include ForkedCLI

    parallelize_me!

    KINDS = [nil, true, 3, 1.5, '', 'true', [], ['a'], [['a']], [{ 'a' => 1 }], {}, { 'a' => 'b' }].freeze
    MAPPINGS = [{}, { 'a' => 'b' }].freeze
    SINGLE_VALUES = [nil, true, 3, 1.5, '', 'true'].freeze
    TEXT = [nil, '', 'true'].freeze

    # The kinds of values that each setting accepts. Anything else is refused.
    ACCEPTED = {
      %w[name description links links.home links.install summary.pattern summary.label] => KINDS,
      %w[tags] => KINDS - MAPPINGS,
      %w[env flags] => [nil, [], ['a'], *MAPPINGS],
      %w[env.a flags.a] => SINGLE_VALUES,
      %w[files summary] => [nil, *MAPPINGS],
      %w[commands.install commands.prepare commands.format files.flag files.separator files.pattern files.map_to_tests] => TEXT,
      %w[files.review files.format] => [nil, 'true'],
      %w[commands.review] => ['true'],
      %w[commands] => [],
      %w[commands.max_exit_status] => [3, 1.5],
      %w[required] => [true],
      %w[skip_in_batch disabled] => [true, *TEXT]
    }.freeze

    BACKTRACE = /\.rb:\d+:in /

    ACCEPTED.each do |settings, accepted|
      settings.each do |setting|
        define_method("test_each_kind_of_value_for_#{setting.tr('.', '_')}") do
          KINDS.each do |value|
            with_project(YAML.dump('tool' => tool_with(setting, value)), files: { 'a.rb' => '' }) do |directory|
              assert_used_or_explained directory, accepted.include?(value) ? 0 : 2, "#{setting}: #{value.inspect}"
            end
          end
        end
      end
    end

    TOOLS = {
      'passes' => { 'commands' => { 'review' => 'true' } },
      'prints' => { 'commands' => { 'review' => 'echo ok' } },
      'fails' => { 'commands' => { 'review' => 'false' } },
      'missing' => { 'commands' => { 'review' => 'absent-tool' } },
      'required' => { 'required' => true, 'commands' => { 'review' => 'absent-tool' } },
      'unprepared' => { 'commands' => { 'prepare' => 'false', 'review' => 'true' } }
    }.freeze

    PASSING = %w[passes prints unprepared].freeze

    # The result follows from which tools ran, in every format
    TOOLS.each_key do |first|
      define_method("test_every_result_after_a_tool_that_#{first}") do
        assert_result [first]
        (TOOLS.keys - [first]).each { |second| assert_result [first, second] }
      end
    end

    LINT = <<~SH
      #!/bin/sh
      [ $# -gt 0 ] || set -- *.rb
      status=0
      for file; do
        grep -q broken "$file" && status=1
        grep -q named "$file" && echo "$file:1: broken"
      done
      exit $status
    SH

    # A retry never passes while something that failed is still broken. The same number always gives the same steps.
    (1..30).each do |number|
      define_method("test_retries_in_random_order_#{number}") do
        config = YAML.dump('lint' => { 'commands' => { 'review' => 'bin/lint' }, 'files' => { 'pattern' => '*.rb' } })

        with_project(config, files: { 'bin/lint' => LINT }) { |directory| RetrySteps.new(self, directory, number).run }
      end
    end

    # A comma separates two paths in `-f`, so no name has one
    FILE_NAMES = [
      'a b.rb', "it's.rb", 'q".rb', '$HOME.rb', '$(echo x).rb', '`id`.rb', 'a;b.rb', 'a|b.rb', 'a&b.rb', '*.rb', '#x.rb', 'a\d.rb',
      'é.rb', '~x.rb', "new\nline.rb", "tab\t.rb", 'a(b).rb', '[a].rb', '!x.rb', '%s.rb', 'a=b.rb', '<x>.rb', '{a}.rb'
    ].freeze

    def test_a_tool_is_given_any_file_name_as_written
      config = YAML.dump('show' => { 'commands' => { 'review' => "printf '%s|'" }, 'files' => { 'pattern' => '*.rb' } })

      with_project(config, files: FILE_NAMES.to_h { |name| [name, ''] }) do |directory|
        FILE_NAMES.each do |name|
          assert_equal "#{name}|", rvw(directory, '-f', name, '--json').json.dig('tools', 0, 'stdout')
        end
      end
    end

    # Changes files, reviews and retries, and keeps track of which failed files are still broken
    class RetrySteps
      FILES = %w[a.rb b.rb c.rb].freeze
      STEPS = %i[fix fix fix break_one review review_one retry_failed retry_failed].freeze

      def initialize(test, directory, number)
        @test = test
        @directory = directory
        @random = Random.new(number)
        @steps = []
        @failed = []
        FILES.each { |file| write(file, '') }
      end

      def run
        3.times { break_one }
        review
        20.times { send(STEPS.sample(random: @random)) }
      end

      private

      def fix = write(any_file, '')
      def break_one = write(any_file, ['broken', 'broken named'].sample(random: @random))
      def any_file = FILES.sample(random: @random)

      def write(file, contents)
        @steps << "#{file}: #{contents}"
        File.write(File.join(@directory, file), contents)
      end

      def broken = FILES.select { |file| File.read(File.join(@directory, file)).include?('broken') }

      def review
        @failed = broken
        assert_equal(@failed.any?, fails?)
      end

      def review_one
        file = any_file
        @failed |= [file] & broken
        assert_equal(broken.include?(file), fails?('-f', file))
      end

      # A retry can also find files that broke later, so it may fail for one of those
      def retry_failed
        @failed &= broken
        failed = fails?('failed')
        assert_equal(true, failed) if @failed.any?
        assert_equal(false, failed) if broken.empty?
        @failed = [] unless failed
      end

      def fails?(*arguments)
        @steps << "rvw #{arguments.join(' ')}"
        @test.send(:rvw, @directory, *arguments).exit_status == 1
      end

      def assert_equal(expected, actual) = @test.assert_equal(expected, actual, @steps.join("\n"))
    end

    private

    def tool_with(setting, value)
      tool = { 'commands' => { 'review' => 'true', 'format' => 'true' }, 'files' => { 'pattern' => '*.rb' } }
      group, name = setting.split('.')
      name ? (tool[group] ||= {})[name] = value : tool[group] = value
      tool
    end

    # Without a backtrace, and with a report when JSON was asked for
    def assert_used_or_explained(directory, exit_status, setting)
      [%w[-f a.rb --json], %w[-f a.rb], %w[--capabilities]].each do |arguments|
        run = rvw(directory, *arguments)

        assert_equal exit_status, run.exit_status, setting
        refute_match BACKTRACE, run.stdout + run.stderr, setting
        assert_kind_of Hash, run.json, setting unless arguments == %w[-f a.rb]
      end
    end

    def assert_result(names)
      ran = names.take(names.index('fails')&.next || names.size)
      exit_status = expected_exit_status(ran)
      passed = (ran & PASSING).size

      with_project(YAML.dump(names.to_h { |name| [name, TOOLS[name]] })) do |directory|
        assert_json directory, exit_status, passed, names
        assert_last_lines directory, [exit_status, expected_mark(exit_status, passed)], names
      end
    end

    def assert_json(directory, exit_status, passed, names)
      run = rvw(directory, '--json')
      assert_equal [exit_status, passed], [run.exit_status, run.json.dig('summary', 'passed')], names.inspect
    end

    def expected_exit_status(ran)
      return 1 if ran.include?('fails')

      ran.include?('required') ? 3 : 0
    end

    def expected_mark(exit_status, passed)
      return '✗' unless exit_status.zero?

      passed.positive? ? '✓' : '-'
    end

    def assert_last_lines(directory, expected, names)
      [[], %w[--format summary], %w[--raw]].each do |format|
        run = rvw(directory, *format)
        assert_equal expected, [run.exit_status, run.last_line[0]], [names, format].inspect
      end
    end
  end
end
