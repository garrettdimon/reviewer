# frozen_string_literal: true

require 'test_helper'
require_relative '../support/quick_cli'

module Reviewer
  # Bugs in Reviewer have mostly been combinations that no single example covered. These try every combination of a
  # few parts, and check what has to be true for all of them.
  class CombinationsCLITest < Minitest::Test
    include QuickCLI

    parallelize_me!

    KINDS = [nil, true, 3, 1.5, '', 'true', [], ['a'], [['a']], [{ 'a' => 1 }], {}, { 'a' => 'b' }].freeze
    MAPPINGS = [{}, { 'a' => 'b' }].freeze
    SINGLE_VALUES = [nil, true, 3, 1.5, '', 'true'].freeze
    TEXT = [nil, '', 'true'].freeze

    # The kinds of values that each setting accepts. Anything else is refused.
    ACCEPTED = {
      %w[name description summary.pattern summary.label] => KINDS,
      %w[links links.home links.install links.ignore_syntax links.disable_syntax] => KINDS,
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

    # The example lists every setting except `disabled`, the older name for `skip_in_batch`
    def test_every_setting_is_covered
      example = YAML.safe_load_file('.reviewer.example.yml').fetch('tool-name-key')
      names = example.flat_map { |group, value| [group, *(value.keys.map { |name| "#{group}.#{name}" } if value.is_a?(Hash))] }
      settings = names.map { |name| name.sub(/\A(env|flags)\..+/, '\1.a') }.uniq

      assert_equal [*settings, 'disabled'].sort, ACCEPTED.keys.flatten.sort
    end

    ACCEPTED.each do |settings, accepted|
      settings.each do |setting|
        define_method("test_each_kind_of_value_for_#{setting.tr('.', '_')}") do
          KINDS.each do |value|
            with_project(YAML.dump('tool' => tool_with(setting, value)), files: { 'a.rb' => '' }) do |directory|
              send(accepted.include?(value) ? :assert_used : :assert_refused, directory, "#{setting}: #{value.inspect}")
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

    STATES = {
      'passes' => 'passed', 'prints' => 'passed', 'fails' => 'failed', 'missing' => 'missing', 'required' => 'missing', 'unprepared' => 'passed'
    }.freeze

    # The result follows from which tools ran, in every format
    TOOLS.each_key do |first|
      define_method("test_every_result_after_a_tool_that_#{first}") do
        assert_result [first]
        (TOOLS.keys - [first]).each { |second| assert_result [first, second] }
      end
    end

    # Fails for a file that says `broken`, and names it only when it also says `named`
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

    # A retry passes only when everything that failed does. The same number always gives the same steps.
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
      config = YAML.dump('show' => { 'commands' => { 'review' => "printf '%s\\0'" }, 'files' => { 'pattern' => '*.rb' } })

      with_project(config, files: FILE_NAMES.to_h { |name| [name, ''] }) do |directory|
        FILE_NAMES.each do |name|
          assert_equal "#{name}\0", rvw(directory, '-f', name, '--json').json.dig('tools', 0, 'stdout')
        end
      end
    end

    # Changes files, reviews and retries, and works out which exit status each run has to have
    class RetrySteps
      FILES = %w[a.rb b.rb c.rb].freeze
      STEPS = %i[fix fix fix break_one review review_one retry_failed retry_failed].freeze

      def initialize(test, directory, number)
        @test = test
        @directory = directory
        @random = Random.new(number)
        @steps = []
        @outstanding = []
        FILES.each { |file| write(file, '') }
      end

      def run
        3.times { break_one }
        send(%i[review review_one review_one].sample(random: @random))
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

      def broken?(files) = files.any? { |file| File.read(File.join(@directory, file)).include?('broken') }

      def review = check(FILES)

      def review_one
        file = any_file
        check([file], '-f', file)
      end

      def retry_failed = check(@outstanding, 'failed')

      # Every file that a failed run checked has to pass in one run before the failure is over
      def check(files, *arguments)
        failed = broken?(files)
        assert_run failed ? 1 : 0, arguments
        @outstanding |= files if failed
        @outstanding = [] if !failed && (@outstanding - files).empty?
      end

      def assert_run(exit_status, arguments)
        @steps << ['rvw', *arguments].join(' ')
        run = @test.send(:rvw, @directory, *arguments)
        @test.assert_equal [exit_status, ''], [run.exit_status, run.stderr], @steps.join("\n")
      end
    end

    private

    def tool_with(setting, value)
      tool = { 'commands' => { 'review' => 'true', 'format' => 'true' }, 'files' => { 'pattern' => '*.rb' } }
      group, name = setting.split('.')
      name ? (tool[group] ||= {})[name] = value : tool[group] = value
      tool
    end

    def assert_used(directory, setting)
      json, _text, capabilities = each_report(directory, 0, setting)

      # A pattern can leave out the file
      assert_includes %w[passed skipped], json.json.dig('tools', 0, 'state'), setting
      assert_equal 'tool', capabilities.json.dig('tools', 0, 'key'), setting
    end

    def assert_refused(directory, setting)
      json, text, = each_report(directory, 2, setting)
      error = json.json['error']

      assert_equal 'invalid_configuration', error['code'], setting
      assert_match(/tool/i, error['message'], setting)
      assert_includes text.stdout, error['message'], setting
    end

    # Naming the tool runs it even when it's set to be skipped
    def each_report(directory, exit_status, setting)
      [%w[tool -f a.rb --json], %w[tool -f a.rb], %w[--capabilities]].map do |arguments|
        rvw(directory, *arguments).tap { |run| assert_equal [exit_status, ''], [run.exit_status, run.stderr], setting }
      end
    end

    def assert_result(names)
      ran = names.take(names.index('fails')&.next || names.size)
      states = names.map { |name| ran.include?(name) ? STATES[name] : 'not_run' }
      exit_status = expected_exit_status(ran)

      with_project(YAML.dump(names.to_h { |name| [name, TOOLS[name]] })) do |directory|
        assert_states directory, [exit_status, states], names
        assert_last_lines directory, [exit_status, expected_mark(exit_status, states)], names
      end
    end

    def assert_states(directory, expected, names)
      run = rvw(directory, '--json')
      assert_equal expected, [run.exit_status, run.json['tools'].map { |tool| tool['state'] }], names.inspect
    end

    def expected_exit_status(ran)
      return 1 if ran.include?('fails')

      ran.include?('required') ? 3 : 0
    end

    def expected_mark(exit_status, states)
      return '✗' unless exit_status.zero?

      states.include?('passed') ? '✓' : '-'
    end

    def assert_last_lines(directory, expected, names)
      [[], %w[--format summary], %w[--raw]].each do |format|
        run = rvw(directory, *format)
        assert_equal expected, [run.exit_status, run.last_line[0]], [names, format].inspect
      end
    end
  end
end
