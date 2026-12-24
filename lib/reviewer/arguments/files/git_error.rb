# frozen_string_literal: true

module Reviewer
  class Arguments
    class Files
      # Why Git couldn't list the requested files, worded for whoever asked for them
      GitError = Struct.new(:problem, :fix) do
        # Interprets a Git command that failed. `git diff` compares two paths instead when it can't use
        # the repository, and then only its usage text shows, so the reason comes from another command.
        # @param stderr [String] everything Git printed
        #
        # @return [GitError] what went wrong, in Git's own words when it isn't a known problem
        def self.from(stderr)
          text = Shell::Result.decode(stderr)
          text = repository_problem if text.include?('git diff --no-index')
          return outside_repository if text.match?(/not a git repository/i)

          new("Git couldn't list the requested files", text.strip)
        end

        # @return [String] why Git can't use the repository, such as one that belongs to another user
        def self.repository_problem = Shell::Result.decode(Open3.capture3('git', 'rev-parse', '--git-dir')[1])

        # @return [GitError] the failure when the current directory isn't in a repository
        def self.outside_repository
          new('Not a git repository', 'Git keywords (staged, modified, etc.) require a git repository')
        end

        # @param error [SystemCallError] why the system couldn't start `git`
        #
        # @return [GitError] the failure when there's no `git` command that can be run
        def self.not_started(error)
          return new("Git couldn't be started", error.message) unless error.is_a?(Errno::ENOENT)

          new("Git isn't installed", 'Git keywords (staged, modified, etc.) require the `git` command')
        end
      end
    end
  end
end
