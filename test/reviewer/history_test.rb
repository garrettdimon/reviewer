# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class HistoryTest < Minitest::Test
    DAMAGED_VALUES = {
      last_prepared_at: 'sometime',
      'true' => ['fast'],
      last_status: :maybe,
      last_failed_files: 'lib/a.rb',
      recorded_files: [1],
      last_requested: ["a\0.rb"],
      outstanding: 'lib/a.rb',
      last_seed: '1; touch ran'
    }.freeze

    def setup
      @history = History.new(file: Reviewer.configuration.history_file)
    end

    def test_initializes_yaml_store
      assert !@history.store.nil?
      assert_equal Reviewer.configuration.history_file, @history.file
    end

    def test_sets_and_gets_values
      @history.set(:tool, :key, 'value')
      assert_equal 'value', @history.get(:tool, :key)
    end

    def test_can_clear_history_store
      @history.set(:tool, :key, 'value')
      assert_equal 'value', @history.get(:tool, :key)

      @history.clear
      assert_nil @history.get(:tool, :key)
    end

    def test_gracefully_handles_clearing_when_history_file_missing
      missing_file = 'very_nonexistent_history_file.yml'
      refute File.exist?(missing_file)

      history = History.new(file: missing_file)
      assert_equal missing_file, history.file

      history.clear
    end

    def test_a_damaged_value_is_ignored_and_dropped
      DAMAGED_VALUES.each do |attribute, value|
        File.write(@history.file, { tool: { attribute => value } }.to_yaml)

        assert_nil @history.get(:tool, attribute), attribute
        assert_match(/it's damaged/, History.new(file: @history.file).find_problem.to_s, attribute)
        @history.set(:tool, :key, 'value')
        assert_equal({ tool: { key: 'value' } }, YAML.load_file(@history.file, permitted_classes: [Symbol]), attribute)
      end
    ensure
      @history.clear
    end

    def test_ignores_a_date_that_does_not_exist
      ['2026-13-45', '2026-01-01 99:00', '2026-01-01 '.ljust(200, 'x')].each do |date|
        @history.set(:tool, :last_prepared_at, date)

        assert_nil @history.get(:tool, :last_prepared_at), date
      end
    ensure
      @history.clear
    end

    def test_saves_through_a_link
      Dir.mktmpdir do |directory|
        shared, link = %w[shared.yml history.yml].map { |name| File.join(directory, name) }
        File.symlink(shared, link)
        2.times { |seed| History.new(file: link).set(:tool, :last_seed, seed) }

        assert File.symlink?(link)
        assert_equal 1, History.new(file: shared).get(:tool, :last_seed)
        assert_nil History.new(file: link).find_problem
      end
    end

    def test_a_save_that_fails_partway_keeps_the_old_file
      Dir.mktmpdir do |directory|
        path = File.join(directory, 'history.yml')
        History.new(file: path).set(:tests, :last_failed_files, file_names('old'))
        before = File.read(path)

        status, problem = save_in_another_process(path, file_names('new'), limit: before.bytesize / 2)

        assert_predicate status, :success?
        assert_match(/File too large/, problem)
        assert_equal before, File.read(path)
        assert_equal ['history.yml'], Dir.children(directory)
      end
    end

    def test_runs_that_save_at_the_same_time_keep_every_result
      Dir.mktmpdir do |directory|
        path = File.join(directory, 'history.yml')
        runs = %w[one two].map do |tool|
          Process.spawn(*ruby("history = Reviewer::History.new(file: ARGV[0])
            50.times { |count| history.set(:\"#{tool}\#{count}\", :last_status, :failed) }"), path)
        end
        runs.each { |run| Process.wait(run) }

        assert_equal 100, YAML.load_file(path, permitted_classes: [Symbol]).size
      end
    end

    private

    def file_names(prefix) = Array.new(200) { |count| "lib/#{prefix}_#{count}.rb" }

    # A limit on file size stops a save partway, as a full disk would
    def save_in_another_process(path, files, limit:)
      script = <<~RUBY
        trap('XFSZ', 'IGNORE')
        Process.setrlimit(:FSIZE, #{limit}, #{limit})
        history = Reviewer::History.new(file: ARGV.shift)
        history.set(:tests, :last_failed_files, ARGV)
        puts history.problem
      RUBY
      output, status = Open3.capture2e(*ruby(script), path, *files)
      [status, output]
    end

    # Requires Reviewer in the script, because `-r` could load gems before Bundler picks their versions
    def ruby(script)
      [RbConfig.ruby, '-I', File.expand_path('../../lib', __dir__), '-e', "require 'reviewer'; #{script}"]
    end
  end
end
