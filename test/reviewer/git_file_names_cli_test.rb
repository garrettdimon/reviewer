# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # Git lists paths from the repository's root and rewrites unusual names. Unless Reviewer allows for
  # both, a changed file is skipped, or a different file with the same name is checked, and the run passes.
  class GitFileNamesCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = <<~YAML
      lint:
        commands:
          review: 'printf "%s\\n"'
        files:
          pattern: '*.rb'
    YAML

    UNUSUAL_NAMES = [' leading space.rb', '"quoted".rb', 'back\\slash.rb', "two\nlines.rb", 'é.rb'].freeze

    STATES = {
      'staged' => ->(git) { git.call('add', '.') },
      'unstaged' => ->(git) { git.call('add', '--intent-to-add', '.') },
      'modified' => ->(git) { git.call('add', '.') },
      'untracked' => ->(_git) {},
      'branched' => ->(git) { git.call('add', '.') }
    }.freeze

    # A name that starts with a dash gets `./`, or a tool would read it as an option
    STATES.each do |keyword, prepare|
      define_method("test_#{keyword}_gives_each_folder_exactly_its_own_files") do
        root = [*UNUSUAL_NAMES, 'root_only.rb', 'same.rb', 'app/same.rb', 'app/only.rb', 'app/-v.rb']

        with_changes(prepare, root) do |directory|
          assert_equal root.sort, files_given(directory, keyword).sort
          assert_equal %w[./-v.rb only.rb same.rb], files_given(File.join(directory, 'app'), keyword).sort
        end
      end
    end

    private

    # Yields a repository whose `app` folder is also a project, with the files left in the state a keyword selects
    def with_changes(prepare, names)
      with_repository(CONFIG, files: { 'app/.reviewer.yml' => CONFIG }) do |directory|
        git = ->(*arguments) { run_git(directory, *arguments) }
        commit_start(git)
        names.each { |name| write_project_file(directory, name, "1\n") }
        prepare.call(git)
        yield directory
      end
    end

    def commit_start(git)
      git.call('add', '.')
      git.call('commit', '--quiet', '-m', 'start')
      git.call('update-ref', 'refs/remotes/origin/main', 'HEAD')
      git.call('symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main')
    end

    def run_git(directory, *)
      identity = %w[-c user.name=Test -c user.email=test@example.com]
      system(GIT_ENVIRONMENT, 'git', '-C', directory, *identity, *, exception: true)
    end

    def files_given(directory, keyword) = rvw(directory, '--json', keyword).json.dig('tools', 0, 'files')
  end
end
