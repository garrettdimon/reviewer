# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # Every way of typing a file's path has to reach the tool. When one doesn't, the check is skipped
  # and the run passes.
  class TypedPathsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    MAPPED = <<~YAML
      tests:
        commands:
          review: 'printf "%s\\n"'
        files:
          pattern: '*_test.rb'
          map_to_tests: minitest
    YAML

    BRACES = <<~YAML
      lint:
        commands:
          review: 'printf "%s\\n"'
        files:
          pattern: '*.{js,ts}'
    YAML

    # Without its files, the command would cover the whole project
    def test_a_file_removed_by_the_prepare_command_does_not_widen_the_run
      config = <<~YAML
        lint:
          commands:
            prepare: rm old.js
            review: echo checked
            format: echo formatted
          files:
            pattern: '*.js'
      YAML
      { 'rvw' => 'checked', 'fmt' => 'formatted' }.each do |program, action|
        with_project(config, files: { 'old.js' => '' }) do |directory|
          assert_includes run_executable(program, directory, '-f', 'old.js').stdout, "#{action} old.js"
        end
      end
    end

    def test_a_source_file_maps_to_its_test_however_its_path_is_typed
      with_project(MAPPED, files: { 'lib/a.rb' => '', 'test/a_test.rb' => '' }) do |directory|
        ['lib/a.rb', './lib/a.rb', File.join(directory, 'lib/a.rb'),
         File.join(File.realpath(directory), 'lib/a.rb')].each do |path|
          assert_equal ['test/a_test.rb'], files_given(directory, path), path
        end
      end
    end

    def test_a_deleted_source_file_still_maps_to_its_test
      with_project(MAPPED, files: { 'test/a_test.rb' => '' }) do |directory|
        assert_equal ['test/a_test.rb'], files_given(directory, './lib/a.rb')
      end
    end

    def test_braces_match_in_a_pattern_without_a_slash
      with_project(BRACES, files: { 'a.js' => '', 'src/b.ts' => '', 'c.css' => '', '{id}.ts' => '' }) do |directory|
        assert_equal ['a.js', 'src/b.ts', '{id}.ts'], files_given(directory, 'a.js', 'src/b.ts', 'c.css', '{id}.ts')
      end
    end

    def test_a_seed_never_replaces_part_of_a_file_name
      with_project("lint:\n  commands:\n    review: echo $SEED\n  files: {}\n", files: { 'p$SEED.rb' => '' }) do |directory|
        output = rvw(directory, '-f', 'p$SEED.rb', '--json').json.dig('tools', 0, 'stdout')

        assert_match(/\A\d+ p\$SEED\.rb\n\z/, output)
      end
    end

    private

    def files_given(directory, *paths)
      rvw(directory, '--json', '-f', paths.join(',')).json.dig('tools', 0, 'files')
    end
  end
end
