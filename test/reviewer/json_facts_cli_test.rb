# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # The JSON says what was asked for, what each tool was given, and why a tool didn't run
  class JSONFactsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      ruby:
        tags: [fast]
        commands:
          review: echo
        files:
          pattern: '*.rb'
      css:
        commands:
          review: echo
        files:
          pattern: '*.css'
      whole:
        commands:
          review: echo
      absent:
        commands:
          install: gem install absent
          review: absent-command
        files:
          pattern: '*.rb'
      linked:
        links:
          install: https://example.com/linked
        commands:
          review: absent-command
      bare:
        commands:
          review: absent-command
      broken:
        commands:
          review: 'false'
        files:
          pattern: '*.rb'
      last:
        commands:
          review: echo
        files:
          pattern: '*.rb'
    YAML

    FILES = { 'a.rb' => '', 'b.rb' => '', 'spaced name.rb' => '' }.freeze

    def test_each_tool_explains_why_it_did_not_run
      with_project(CONFIG, files: FILES) do |directory|
        tools = tools_by_key(rvw(directory, '--json', '-f', 'a.rb'))

        assert_equal(
          {
            'ruby' => nil, 'css' => 'no_matching_files', 'whole' => 'does_not_accept_files',
            'absent' => 'command_not_found', 'linked' => 'does_not_accept_files', 'bare' => 'does_not_accept_files',
            'broken' => nil, 'last' => 'earlier_failure'
          },
          tools.transform_values { |tool| tool['reason'] }
        )
      end
    end

    def test_files_lists_only_the_paths_a_command_was_given
      with_project(CONFIG, files: FILES) do |directory|
        tools = tools_by_key(rvw(directory, '--json', '-f', 'a.rb,spaced name.rb,gone.rb,c.css'))

        assert_equal ['a.rb', 'spaced name.rb'], tools.dig('ruby', 'files')
        assert_equal ['a.rb', 'spaced name.rb'], tools.dig('absent', 'files')
        %w[css whole last].each { |key| refute tools[key].key?('files'), key }
      end
    end

    # A tool can be given other paths than the ones requested, or none
    def test_files_and_request_differ_when_a_tool_maps_paths
      config = "tests:\n  commands:\n    review: echo\n  files:\n    map_to_tests: minitest\n"

      with_repository(config, files: { 'lib/a.rb' => '', 'test/a_test.rb' => '' }) do |directory|
        assert system('git', 'add', 'lib', chdir: directory)
        report = rvw(directory, '--json', 'staged').json

        assert_equal [%w[lib/a.rb], %w[test/a_test.rb]], [report.dig('request', 'files'), report.dig('tools', 0, 'files')]
      end
    end

    def test_a_whole_project_retry_was_given_no_files
      with_project("whole:\n  commands:\n    review: echo a.rb:1:2; false\n", files: FILES) do |directory|
        rvw(directory)
        tool = rvw(directory, '--json', 'failed').json['tools'].first

        assert_equal 'failed', tool['state']
        refute tool.key?('files')
      end
    end

    def test_links_that_are_not_a_mapping_give_no_install_hint
      ['', 'https://example.com'].each do |links|
        with_project("herb:\n  links: #{links}\n  commands:\n    review: rvw-absent-tool\n") do |directory|
          tool = rvw(directory, '--json').json['tools'].first

          assert_equal ['missing', nil], tool.values_at('state', 'install')
        end
      end
    end

    def test_a_passing_tool_without_files_has_none_of_the_extra_fields
      with_project(CONFIG) do |directory|
        tool = tools_by_key(rvw(directory, '--json', 'ruby'))['ruby']

        assert_empty tool.keys & %w[files reason install]
      end
    end

    def test_a_missing_tool_includes_how_to_install_it
      with_project(CONFIG) do |directory|
        tools = tools_by_key(rvw(directory, '--json', 'absent', 'linked', 'bare'))

        assert_equal 'gem install absent', tools.dig('absent', 'install')
        assert_equal 'https://example.com/linked', tools.dig('linked', 'install')
        refute tools['bare'].key?('install')
      end
    end

    def test_request_repeats_what_was_asked_for
      with_project(CONFIG, files: FILES.merge('c.css' => '')) do |directory|
        {
          %w[] => [[], []],
          %w[ruby] => [%w[ruby], []],
          %w[ruby -t fast -f b.rb,a.rb,c.css] => [%w[ruby fast], %w[a.rb b.rb c.css]]
        }.each do |arguments, (selectors, files)|
          request = rvw(directory, '--json', *arguments).json['request']

          assert_equal({ 'selectors' => selectors, 'files' => files }, request)
        end
      end
    end

    def test_reports_without_tools_leave_out_the_request
      with_project(CONFIG) do |directory|
        [%w[failed], %w[unknown], %w[-f]].each do |arguments|
          refute rvw(directory, '--json', *arguments).json.key?('request')
        end
      end
    end

    private

    def tools_by_key(run) = run.json['tools'].to_h { |tool| [tool['tool'], tool] }
  end
end
