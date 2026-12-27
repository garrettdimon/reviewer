# frozen_string_literal: true

module Reviewer
  class Arguments
    class Files
      # Lists files with Git, as exact paths from the current directory
      module GitPaths
        # `-z` keeps Git from quoting unusual names. `ls-files` is always relative to the current directory.
        DIFF = %w[diff --name-only --relative -z].freeze
        UNTRACKED = %w[ls-files --others --exclude-standard -z].freeze

        # Separates the paths Git printed. Output is read as UTF-8 like any other command's, so the
        # paths match the real files regardless of locale.
        # @param stdout [String] the output of either command
        #
        # @return [Array<String>] the paths, with `./` before any that a tool could read as an option
        def self.parse(stdout)
          Shell::Result.decode(stdout).split("\0").map { |path| ProjectPath.argument(path) }
        end
      end
    end
  end
end
